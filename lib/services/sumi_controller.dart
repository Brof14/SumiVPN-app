import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_singbox_client/flutter_singbox_client.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';

import '../models/sumi_server.dart';
import '../models/sumi_subscription.dart';
import 'singbox_config_builder.dart';
import 'subscription_response_parser.dart';
import 'vless_uri_parser.dart';

class SumiController extends ChangeNotifier {
  SumiController();

  static const _serversKey = 'sumi.servers.v1';
  static const _subscriptionsKey = 'sumi.subscriptions.v1';
  static const _selectedServerKey = 'sumi.selected_server.v1';
  static const _dnsKey = 'sumi.dns.v1';
  static const _maxSavedServers = 64;
  static const _maxSubscriptionBytes = 2 * 1024 * 1024;

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  final SingboxClient _client = SingboxClient();
  final List<StreamSubscription<dynamic>> _eventSubscriptions = [];

  List<SumiServer> _servers = [];
  List<SumiSubscription> _subscriptions = [];
  String? _selectedServerId;
  SumiDns _dns = SumiDns.cloudflare;
  ServiceState _serviceState = ServiceState.stopped;
  TrafficStats _trafficStats = TrafficStats.zero;
  DateTime? _connectedAt;
  Timer? _durationTicker;
  Timer? _subscriptionTicker;
  String? _lastError;
  String? _initializationError;
  String _coreVersion = '';
  bool _initializing = true;
  bool _busy = false;
  Future<void>? _initializationFuture;

  List<SumiServer> get servers => List.unmodifiable(_servers);
  List<SumiSubscription> get subscriptions => List.unmodifiable(_subscriptions);
  SumiDns get dns => _dns;
  String get profileUuid => selectedServer?.uuid ?? '';
  ServiceState get serviceState => _serviceState;
  TrafficStats get trafficStats => _trafficStats;
  String get coreVersion => _coreVersion;
  String? get lastError => _lastError;
  String? get initializationError => _initializationError;
  bool get initializing => _initializing;
  bool get busy => _busy;
  bool get connected => _serviceState.isRunning;
  bool get connecting => _serviceState == ServiceState.starting;
  bool get disconnecting => _serviceState == ServiceState.stopping;
  bool get transitioning => _serviceState.isTransitioning;
  Duration get connectionDuration => _connectedAt == null
      ? Duration.zero
      : DateTime.now().difference(_connectedAt!);

  SumiServer? get selectedServer {
    for (final server in _servers) {
      if (server.id == _selectedServerId) return server;
    }
    return _servers.isEmpty ? null : _servers.first;
  }

  SumiSubscription? get selectedSubscription {
    final subscriptionId = selectedServer?.subscriptionId;
    if (subscriptionId == null) return null;
    for (final subscription in _subscriptions) {
      if (subscription.id == subscriptionId) return subscription;
    }
    return null;
  }

  SumiSubscription? subscriptionForServer(SumiServer server) {
    final id = server.subscriptionId;
    if (id == null) return null;
    for (final subscription in _subscriptions) {
      if (subscription.id == id) return subscription;
    }
    return null;
  }

  Future<void> initialize() {
    if (!_initializing && _eventSubscriptions.isNotEmpty) {
      return Future<void>.value();
    }
    return _initializationFuture ??=
        Future<void>.microtask(_initialize).whenComplete(() {
      _initializationFuture = null;
    });
  }

  Future<void> _initialize() async {
    _initializing = true;
    _initializationError = null;
    notifyListeners();

    try {
      await Future.wait(
        _eventSubscriptions.map((subscription) => subscription.cancel()),
      );
      _eventSubscriptions.clear();

      final storedServers = await _storage.read(key: _serversKey);
      if (storedServers != null && storedServers.isNotEmpty) {
        final decoded = jsonDecode(storedServers) as List<dynamic>;
        _servers = decoded
            .map(
              (item) => SumiServer.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList();
      }

      final storedSubscriptions = await _storage.read(
        key: _subscriptionsKey,
      );
      if (storedSubscriptions != null && storedSubscriptions.isNotEmpty) {
        final decoded = jsonDecode(storedSubscriptions) as List<dynamic>;
        _subscriptions = decoded
            .map(
              (item) => SumiSubscription.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList();
      }

      _selectedServerId = await _storage.read(key: _selectedServerKey);
      if (_selectedServerId == null ||
          !_servers.any((server) => server.id == _selectedServerId)) {
        _selectedServerId = _servers.isEmpty ? null : _servers.first.id;
        await _storage.write(
          key: _selectedServerKey,
          value: _selectedServerId,
        );
      }
      _dns = SumiDnsDetails.fromName(await _storage.read(key: _dnsKey));

      await _client.initialize();
      try {
        _coreVersion = await _client.getCoreVersion();
      } catch (_) {
        _coreVersion = '';
      }

      _eventSubscriptions.add(
        _client.serviceStateStream.listen(_handleServiceState),
      );
      _eventSubscriptions.add(_client.faultStream.listen(_handleFault));
      _eventSubscriptions.add(_client.trafficStatsStream.listen((stats) {
        _trafficStats = stats;
        notifyListeners();
      }));

      _handleServiceState(await _client.getServiceState());
      _subscriptionTicker?.cancel();
      _subscriptionTicker = Timer.periodic(
        const Duration(minutes: 15),
        (_) => unawaited(refreshDueSubscriptions()),
      );
    } catch (error) {
      for (final subscription in _eventSubscriptions) {
        try {
          await subscription.cancel();
        } catch (_) {
          // Continue cleanup so a manual retry can attach fresh listeners.
        }
      }
      _eventSubscriptions.clear();
      _initializationError = _friendlyError(error);
    } finally {
      _initializing = false;
      notifyListeners();
      unawaited(refreshDueSubscriptions());
    }
  }

  /// Accepts a raw VLESS share link or a normal HTTPS subscription URL.
  /// Subscription URLs are credentials and are kept in encrypted storage.
  Future<int> importText(String source) async {
    final trimmed = source.trim();
    if (trimmed.isEmpty) {
      throw const VlessParseException(
        'Вставьте ссылку подписки или ключ сервера.',
      );
    }
    if (_busy || transitioning) {
      throw const VlessParseException(
        'Дождитесь завершения текущей операции.',
      );
    }

    _busy = true;
    _lastError = null;
    notifyListeners();

    try {
      final uri = Uri.tryParse(trimmed);
      if (uri != null &&
          (uri.scheme.toLowerCase() == 'https' ||
              uri.scheme.toLowerCase() == 'http') &&
          uri.host.isNotEmpty) {
        if (!_isSafeSubscriptionUri(uri)) {
          throw const VlessParseException(
            'Ссылка подписки должна быть публичной HTTPS-ссылкой без логина и пароля.',
          );
        }
        final response = await _downloadSubscription(uri);
        final document = SubscriptionResponseParser.parse(
          body: response.body,
          headers: response.headers,
          sourceUrl: uri,
        );
        final parsedServers = VlessUriParser.parseMany(document.content);
        return await _saveSubscription(
          url: uri.toString(),
          document: document,
          parsedServers: parsedServers,
        );
      }

      final parsedServers = VlessUriParser.parseMany(trimmed);
      return await _saveManualServers(parsedServers);
    } catch (error) {
      _lastError = _friendlyError(error);
      rethrow;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<int> _saveManualServers(List<SumiServer> parsedServers) async {
    final existing = _servers.map((server) => server.id).toSet();
    final added = parsedServers
        .where((server) => !existing.contains(server.id))
        .toList();

    if (_servers.length + added.length > _maxSavedServers) {
      throw const VlessParseException(
        'На устройстве можно сохранить не более 64 серверов. '
        'Удалите ненужные профили и попробуйте ещё раз.',
      );
    }
    if (added.isEmpty) return 0;

    final nextServers = [..._servers, ...added];
    final nextSelectedServerId = _selectedServerId ?? added.first.id;
    await _persistAll(
      nextServers: nextServers,
      nextSubscriptions: _subscriptions,
      selectedServerId: nextSelectedServerId,
    );
    _servers = nextServers;
    _selectedServerId = nextSelectedServerId;
    return added.length;
  }

  Future<int> _saveSubscription({
    required String url,
    required ParsedSubscriptionDocument document,
    required List<SumiServer> parsedServers,
  }) async {
    SumiSubscription? previous;
    for (final item in _subscriptions) {
      if (item.url == url) {
        previous = item;
        break;
      }
    }

    final id = previous?.id ??
        DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final imported = parsedServers
        .map(
          (server) => server.copyWith(
            id: '${server.id}::subscription::$id',
            subscriptionId: id,
          ),
        )
        .toList();

    final otherServers = _servers
        .where((server) => server.subscriptionId != id)
        .toList();
    if (otherServers.length + imported.length > _maxSavedServers) {
      throw const VlessParseException(
        'Подписка превышает лимит в 64 сервера. '
        'Удалите ненужные серверы или импортируйте другой профиль.',
      );
    }

    final nextServers = [...otherServers, ...imported];
    final selectedStillExists =
        nextServers.any((server) => server.id == _selectedServerId);
    final nextSelectedServerId = selectedStillExists
        ? _selectedServerId
        : imported.first.id;

    final now = DateTime.now().toUtc();
    final nextSubscription = document.toSubscription(
      id: id,
      url: url,
      serverIds: imported.map((server) => server.id).toList(),
      updatedAt: now,
      previous: previous,
    );
    final nextSubscriptions = [
      ..._subscriptions.where((subscription) => subscription.id != id),
      nextSubscription,
    ];

    await _persistAll(
      nextServers: nextServers,
      nextSubscriptions: nextSubscriptions,
      selectedServerId: nextSelectedServerId,
    );
    _servers = nextServers;
    _subscriptions = nextSubscriptions;
    _selectedServerId = nextSelectedServerId;
    return imported.length;
  }

  Future<void> _persistAll({
    required List<SumiServer> nextServers,
    required List<SumiSubscription> nextSubscriptions,
    required String? selectedServerId,
  }) async {
    await Future.wait([
      _storage.write(
        key: _serversKey,
        value: jsonEncode(nextServers.map((server) => server.toJson()).toList()),
      ),
      _storage.write(
        key: _subscriptionsKey,
        value: jsonEncode(
          nextSubscriptions.map((item) => item.toJson()).toList(),
        ),
      ),
      _storage.write(key: _selectedServerKey, value: selectedServerId),
    ]);
  }

  Future<_DownloadedSubscription> _downloadSubscription(
    Uri initialUri,
  ) async {
    final client = http.Client();
    final deadline = DateTime.now().add(const Duration(seconds: 45));
    var uri = initialUri;

    try {
      for (var redirectCount = 0; redirectCount <= 5; redirectCount++) {
        if (DateTime.now().isAfter(deadline)) {
          throw const VlessParseException(
            'Загрузка подписки заняла слишком много времени.',
          );
        }

        final request = http.Request('GET', uri)
          ..followRedirects = false
          ..headers['User-Agent'] = 'SumiVPN/1.0'
          ..headers['Accept'] = 'text/plain, application/json, */*;q=0.8';

        final response = await client
            .send(request)
            .timeout(const Duration(seconds: 20));

        if (response.isRedirect) {
          final location = response.headers['location'];
          await response.stream.drain();
          if (location == null || redirectCount == 5) {
            throw const VlessParseException(
              'Не удалось открыть ссылку подписки: слишком много перенаправлений.',
            );
          }

          final nextUri = uri.resolve(location);
          if (!_isSafeSubscriptionUri(nextUri)) {
            throw const VlessParseException(
              'Перенаправление ведёт на небезопасный адрес. Загрузка остановлена.',
            );
          }
          uri = nextUri;
          continue;
        }

        if (response.statusCode < 200 || response.statusCode >= 300) {
          await response.stream.drain();
          throw VlessParseException(
            'Сервер подписки вернул HTTP ${response.statusCode}.',
          );
        }

        final contentLength = response.contentLength;
        if (contentLength != null && contentLength > _maxSubscriptionBytes) {
          await response.stream.drain();
          throw const VlessParseException(
            'Файл подписки превышает 2 МБ.',
          );
        }

        final headers = <String, String>{
          for (final entry in response.headers.entries)
            entry.key.toLowerCase(): entry.value,
        };
        final bytes = BytesBuilder(copy: false);
        var receivedBytes = 0;
        try {
          await for (final chunk in response.stream.timeout(
            const Duration(seconds: 20),
          )) {
            if (DateTime.now().isAfter(deadline)) {
              throw const VlessParseException(
                'Загрузка подписки заняла слишком много времени.',
              );
            }
            receivedBytes += chunk.length;
            if (receivedBytes > _maxSubscriptionBytes) {
              throw const VlessParseException(
                'Файл подписки превышает 2 МБ.',
              );
            }
            bytes.add(chunk);
          }

          return _DownloadedSubscription(
            body: utf8.decode(bytes.takeBytes(), allowMalformed: false),
            headers: headers,
          );
        } on FormatException {
          throw const VlessParseException(
            'Сервер подписки вернул данные в неизвестной кодировке.',
          );
        } on TimeoutException {
          throw const VlessParseException(
            'Сервер подписки не ответил вовремя. Попробуйте ещё раз.',
          );
        }
      }

      throw const VlessParseException(
        'Не удалось открыть ссылку подписки.',
      );
    } on TimeoutException {
      throw const VlessParseException(
        'Превышено время ожидания ответа сервера подписки.',
      );
    } finally {
      client.close();
    }
  }

  bool _isSafeSubscriptionUri(Uri uri) {
    if (uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return false;
    }

    final host = uri.host.toLowerCase();
    if (host == 'localhost' ||
        host.endsWith('.localhost') ||
        host.endsWith('.local')) {
      return false;
    }

    final address = InternetAddress.tryParse(host);
    if (address == null) return true;
    if (address.isLoopback || address.isLinkLocal || address.isMulticast) {
      return false;
    }

    final bytes = address.rawAddress;
    if (address.type == InternetAddressType.IPv4) {
      final first = bytes[0];
      final second = bytes[1];
      if (first == 0 ||
          first == 10 ||
          first == 127 ||
          (first == 169 && second == 254) ||
          (first == 172 && second >= 16 && second <= 31) ||
          (first == 192 && second == 168)) {
        return false;
      }
    } else if (bytes[0] == 0xfc ||
        bytes[0] == 0xfd ||
        (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80)) {
      return false;
    }
    return true;
  }

  Future<bool> refreshSubscription(String id) async {
    if (_busy || transitioning) return false;
    final index = _subscriptions.indexWhere((item) => item.id == id);
    if (index < 0) return false;

    final previous = _subscriptions[index];
    _busy = true;
    _lastError = null;
    notifyListeners();
    try {
      final uri = Uri.parse(previous.url);
      if (!_isSafeSubscriptionUri(uri)) {
        throw const VlessParseException(
          'Сохранённая ссылка подписки больше не является безопасной HTTPS-ссылкой.',
        );
      }

      final response = await _downloadSubscription(uri);
      final document = SubscriptionResponseParser.parse(
        body: response.body,
        headers: response.headers,
        sourceUrl: uri,
      );
      final parsedServers = VlessUriParser.parseMany(document.content);
      await _saveSubscription(
        url: previous.url,
        document: document,
        parsedServers: parsedServers,
      );
      return true;
    } catch (error) {
      // Keep the last working server list and metadata if refresh fails.
      _lastError = _friendlyError(error);
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> refreshDueSubscriptions() async {
    if (_busy || transitioning || _subscriptions.isEmpty) return;
    final now = DateTime.now().toUtc();
    final due = _subscriptions.where((subscription) {
      return !subscription.updatedAt
          .add(Duration(hours: subscription.updateIntervalHours))
          .isAfter(now);
    }).map((item) => item.id).toList();

    for (final id in due) {
      if (_busy || transitioning) break;
      await refreshSubscription(id);
    }
  }

  Future<bool> removeSubscription(String id) async {
    if (_busy || transitioning) return false;
    if (!_subscriptions.any((item) => item.id == id)) return false;

    _busy = true;
    notifyListeners();
    try {
      final nextServers = _servers
          .where((server) => server.subscriptionId != id)
          .toList();
      final nextSubscriptions =
          _subscriptions.where((item) => item.id != id).toList();
      final selectedWasRemoved =
          !nextServers.any((server) => server.id == _selectedServerId);
      final nextSelectedServerId = selectedWasRemoved
          ? (nextServers.isEmpty ? null : nextServers.first.id)
          : _selectedServerId;

      if (connected && selectedWasRemoved) await _client.disconnect();
      await _persistAll(
        nextServers: nextServers,
        nextSubscriptions: nextSubscriptions,
        selectedServerId: nextSelectedServerId,
      );
      _servers = nextServers;
      _subscriptions = nextSubscriptions;
      _selectedServerId = nextSelectedServerId;
      return true;
    } catch (error) {
      _lastError = _friendlyError(error);
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> selectServer(String id) async {
    if (_busy || transitioning) return false;
    if (!_servers.any((server) => server.id == id)) return false;
    if (_selectedServerId == id) return true;

    _busy = true;
    notifyListeners();
    var succeeded = false;
    try {
      if (connected) await _client.disconnect();
      await _storage.write(key: _selectedServerKey, value: id);
      _selectedServerId = id;
      succeeded = true;
    } catch (error) {
      _lastError = _friendlyError(error);
    } finally {
      _busy = false;
      notifyListeners();
    }
    return succeeded;
  }

  Future<bool> removeServer(String id) async {
    if (_busy || transitioning) return false;
    if (!_servers.any((server) => server.id == id)) return false;

    _busy = true;
    notifyListeners();

    try {
      final removedServer = _servers.firstWhere((server) => server.id == id);
      if (connected && _selectedServerId == id) {
        await _client.disconnect();
      }

      final remaining = _servers.where((server) => server.id != id).toList();
      final nextSelectedId = _selectedServerId == id
          ? (remaining.isEmpty ? null : remaining.first.id)
          : _selectedServerId;
      final nextSubscriptions = _subscriptions.map((subscription) {
        if (subscription.id != removedServer.subscriptionId) {
          return subscription;
        }
        return SumiSubscription(
          id: subscription.id,
          url: subscription.url,
          title: subscription.title,
          serverIds:
              subscription.serverIds.where((serverId) => serverId != id).toList(),
          updatedAt: subscription.updatedAt,
          uploadBytes: subscription.uploadBytes,
          downloadBytes: subscription.downloadBytes,
          totalBytes: subscription.totalBytes,
          hasUserInfo: subscription.hasUserInfo,
          expiresAt: subscription.expiresAt,
          updateIntervalHours: subscription.updateIntervalHours,
          webPageUrl: subscription.webPageUrl,
          supportUrl: subscription.supportUrl,
          announcement: subscription.announcement,
        );
      }).toList();

      await _persistAll(
        nextServers: remaining,
        nextSubscriptions: nextSubscriptions,
        selectedServerId: nextSelectedId,
      );
      _servers = remaining;
      _subscriptions = nextSubscriptions;
      _selectedServerId = nextSelectedId;
      return true;
    } catch (error) {
      _lastError = _friendlyError(error);
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> setDns(SumiDns value) async {
    if (_busy || transitioning) return false;
    if (_dns == value) return true;

    _busy = true;
    notifyListeners();
    try {
      await _storage.write(key: _dnsKey, value: value.name);
      _dns = value;
      _lastError = null;
      return true;
    } catch (error) {
      _lastError = _friendlyError(error);
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> toggleConnection() async {
    if (_busy || transitioning) return;

    _busy = true;
    _lastError = null;
    notifyListeners();

    try {
      if (connected) {
        await _client.disconnect();
        return;
      }

      final server = selectedServer;
      if (server == null) {
        throw const VlessParseException(
          'Сначала добавьте ссылку подписки или сервер.',
        );
      }

      final config = SingboxConfigBuilder.build(server: server, dns: _dns);
      await _client.checkConfig(config);

      final permissionGranted = await _client.requestVPNPermission();
      if (!permissionGranted) {
        throw const VlessParseException(
          'Для подключения необходимо разрешить создание VPN-подключения.',
        );
      }

      try {
        await Permission.notification.request();
      } catch (_) {
        // VPN permission remains mandatory even when notification permission
        // is not available on the current Android version.
      }

      await _client.connect(
        SessionOptions(
          config: config,
          networkMode: NetworkMode.vpn,
          allowBypass: false,
          killSwitch: false,
          notification: const NotificationConfig(
            title: 'Sumi VPN',
            channelName: 'Sumi VPN',
            showTrafficStats: true,
            showStopButton: true,
            stopButtonLabel: 'Отключить',
          ),
        ),
      );
    } catch (error) {
      _lastError = _friendlyError(error);
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  void clearError() {
    _lastError = null;
    notifyListeners();
  }

  void _handleServiceState(ServiceState state) {
    _serviceState = state;
    if (state.isRunning) {
      _connectedAt ??= DateTime.now();
      _durationTicker ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => notifyListeners(),
      );
      _lastError = null;
    } else if (state.isIdle) {
      _connectedAt = null;
      _durationTicker?.cancel();
      _durationTicker = null;
      _trafficStats = TrafficStats.zero;
    }
    notifyListeners();
  }

  void _handleFault(String message) {
    _lastError = message.trim().isEmpty
        ? 'Не удалось запустить VPN. Проверьте ключ и доступность сервера.'
        : message;
    notifyListeners();
  }

  String _friendlyError(Object error) {
    if (error is VlessParseException) return error.message;
    final value = error.toString();
    if (value.contains('TimeoutException')) {
      return 'Превышено время ожидания. Проверьте подключение к интернету.';
    }
    return value
        .replaceFirst('PlatformException(', '')
        .replaceFirst('Exception: ', '')
        .replaceFirst(RegExp(r'\)$'), '');
  }

  @override
  void dispose() {
    _durationTicker?.cancel();
    _subscriptionTicker?.cancel();
    for (final subscription in _eventSubscriptions) {
      subscription.cancel();
    }
    _eventSubscriptions.clear();
    unawaited(_client.dispose());
    super.dispose();
  }
}

class _DownloadedSubscription {
  const _DownloadedSubscription({
    required this.body,
    required this.headers,
  });

  final String body;
  final Map<String, String> headers;
}
