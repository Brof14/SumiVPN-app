import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_singbox_client/flutter_singbox_client.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';

import '../models/sumi_server.dart';
import 'singbox_config_builder.dart';
import 'vless_uri_parser.dart';

class SumiController extends ChangeNotifier {
  SumiController();

  static const _serversKey = 'sumi.servers.v1';
  static const _selectedServerKey = 'sumi.selected_server.v1';
  static const _dnsKey = 'sumi.dns.v1';
  static const _maxSavedServers = 64;

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  final SingboxClient _client = SingboxClient();
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  List<SumiServer> _servers = [];
  String? _selectedServerId;
  SumiDns _dns = SumiDns.cloudflare;
  ServiceState _serviceState = ServiceState.stopped;
  TrafficStats _trafficStats = TrafficStats.zero;
  DateTime? _connectedAt;
  Timer? _durationTicker;
  String? _lastError;
  String? _initializationError;
  String _coreVersion = '';
  bool _initializing = true;
  bool _busy = false;
  Future<void>? _initializationFuture;

  List<SumiServer> get servers => List.unmodifiable(_servers);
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

  Future<void> initialize() {
    if (!_initializing && _subscriptions.isNotEmpty) {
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
      await Future.wait(_subscriptions.map((subscription) => subscription.cancel()));
      _subscriptions.clear();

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

      _selectedServerId = await _storage.read(key: _selectedServerKey);
      if (_selectedServerId == null ||
          !_servers.any((server) => server.id == _selectedServerId)) {
        _selectedServerId = _servers.isEmpty ? null : _servers.first.id;
        await _storage.write(key: _selectedServerKey, value: _selectedServerId);
      }
      _dns = SumiDnsDetails.fromName(await _storage.read(key: _dnsKey));

      await _client.initialize();
      try {
        _coreVersion = await _client.getCoreVersion();
      } catch (_) {
        _coreVersion = '';
      }

      _subscriptions.add(_client.serviceStateStream.listen(_handleServiceState));
      _subscriptions.add(_client.faultStream.listen(_handleFault));
      _subscriptions.add(_client.trafficStatsStream.listen((stats) {
        _trafficStats = stats;
        notifyListeners();
      }));

      _handleServiceState(await _client.getServiceState());
    } catch (error) {
      for (final subscription in _subscriptions) {
        try {
          await subscription.cancel();
        } catch (_) {
          // Continue cleanup so a manual retry can attach fresh listeners.
        }
      }
      _subscriptions.clear();
      _initializationError = _friendlyError(error);
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  Future<int> importText(String source) async {
    final trimmed = source.trim();
    if (trimmed.isEmpty) {
      throw const VlessParseException('Вставьте VLESS-ключ или HTTPS-ссылку подписки.');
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
      var content = trimmed;
      final uri = Uri.tryParse(trimmed);
      if (uri != null &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          uri.host.isNotEmpty) {
        if (uri.scheme != 'https') {
          throw const VlessParseException(
            'Ссылки подписок должны использовать HTTPS.',
          );
        }

        if (uri.userInfo.isNotEmpty) {
          throw const VlessParseException(
            'В ссылке подписки не должны быть указаны логин и пароль.',
          );
        }
        content = await _downloadSubscription(uri);
      }

      final parsed = VlessUriParser.parseMany(content);
      final existing = _servers.map((server) => server.id).toSet();
      final added = parsed.where((server) => !existing.contains(server.id)).toList();

      if (_servers.length + added.length > _maxSavedServers) {
        throw const VlessParseException(
          'На устройстве можно сохранить не более 64 серверов. '
          'Удалите ненужные профили и попробуйте ещё раз.',
        );
      }

      if (added.isNotEmpty) {
        final nextServers = [..._servers, ...added];
        final nextSelectedServerId = _selectedServerId ?? added.first.id;
        await _storage.write(
          key: _serversKey,
          value: jsonEncode(nextServers.map((server) => server.toJson()).toList()),
        );
        await _storage.write(
          key: _selectedServerKey,
          value: nextSelectedServerId,
        );
        _servers = nextServers;
        _selectedServerId = nextSelectedServerId;
      }
      return added.length;
    } catch (error) {
      _lastError = _friendlyError(error);
      rethrow;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<String> _downloadSubscription(Uri initialUri) async {
    const maxBytes = 2 * 1024 * 1024;
    final client = http.Client();
    final deadline = DateTime.now().add(const Duration(seconds: 60));
    var uri = initialUri;

    try {
      for (var redirectCount = 0; redirectCount <= 3; redirectCount++) {
        if (DateTime.now().isAfter(deadline)) {
          throw const VlessParseException(
            'Загрузка подписки заняла слишком много времени.',
          );
        }
        final request = http.Request('GET', uri)
          ..followRedirects = false
          ..headers['User-Agent'] = 'SumiVPN/1.0';

        final response = await client
            .send(request)
            .timeout(const Duration(seconds: 20));

        if (response.isRedirect) {
          final location = response.headers['location'];
          await response.stream.listen((_) {}).cancel();

          if (location == null || redirectCount == 3) {
            throw const VlessParseException(
              'Не удалось открыть ссылку подписки: слишком много перенаправлений.',
            );
          }

          final nextUri = uri.resolve(location);
          if (nextUri.scheme != 'https' ||
              nextUri.host.isEmpty ||
              nextUri.userInfo.isNotEmpty) {
            throw const VlessParseException(
              'Ссылка подписки должна оставаться защищённой HTTPS-ссылкой.',
            );
          }
          uri = nextUri;
          continue;
        }

        if (response.statusCode < 200 || response.statusCode >= 300) {
          await response.stream.listen((_) {}).cancel();
          throw VlessParseException(
            'Сервер подписки вернул HTTP ${response.statusCode}.',
          );
        }

        final contentLength = response.contentLength;
        if (contentLength != null && contentLength > maxBytes) {
          await response.stream.listen((_) {}).cancel();
          throw const VlessParseException(
            'Файл подписки превышает 2 МБ.',
          );
        }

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
            if (receivedBytes > maxBytes) {
              throw const VlessParseException(
                'Файл подписки превышает 2 МБ.',
              );
            }
            bytes.add(chunk);
          }
          return utf8.decode(bytes.takeBytes()).trim();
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
      if (connected && _selectedServerId == id) {
        await _client.disconnect();
      }

      final remaining = _servers.where((server) => server.id != id).toList();
      final nextSelectedId = _selectedServerId == id
          ? (remaining.isEmpty ? null : remaining.first.id)
          : _selectedServerId;

      await _storage.write(
        key: _serversKey,
        value: jsonEncode(remaining.map((server) => server.toJson()).toList()),
      );
      await _storage.write(
        key: _selectedServerKey,
        value: nextSelectedId,
      );

      _servers = remaining;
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
        throw const VlessParseException('Сначала добавьте VLESS-ключ.');
      }

      final config = SingBoxConfigBuilder.build(server: server, dns: _dns);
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
        // Android may still run a foreground service when notification
        // permission is denied. VPN permission remains mandatory.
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
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
    unawaited(_client.dispose());
    super.dispose();
  }
}
