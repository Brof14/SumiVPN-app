import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_singbox_client/flutter_singbox_client.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';

import '../app_version.dart';
import '../models/sumi_server.dart';
import '../models/sumi_subscription.dart';
import 'singbox_config_builder.dart';
import 'subscription_response_parser.dart';
import 'sumi_access_key.dart';
import 'sumi_account_client.dart';
import 'vless_uri_parser.dart';

class SumiController extends ChangeNotifier {
  SumiController();

  static const _serversKey = 'sumi.servers.v1';
  static const _subscriptionsKey = 'sumi.subscriptions.v1';
  static const _selectedServerKey = 'sumi.selected_server.v1';
  static const _dnsKey = 'sumi.dns.v1';
  static const _accessKeyKey = 'sumi.access_key.v1';
  static const _accountExpiresKey = 'sumi.account_expires.v1';
  static const _snowEnabledKey = 'sumi.snow_enabled.v1';
  static const _killSwitchKey = 'sumi.kill_switch.v1';
  static const _splitTunnelKey = 'sumi.split_tunnel.v1';
  static const _splitPackagesKey = 'sumi.split_packages.v1';
  static const _hardwareIdKey = 'sumi.hwid.v1';
  static const String keySubscriptionId = 'sumi-key';
  static const String keySubscriptionUrlPrefix = 'key://';
  static const _maxSavedServers = 256;
  static const _maxSubscriptionBytes = 16 * 1024 * 1024;

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  final SingboxClient _client = SingboxClient();
  final List<StreamSubscription<dynamic>> _eventSubscriptions = [];

  List<SumiServer> _servers = [];
  List<SumiSubscription> _subscriptions = [];
  String? _selectedServerId;
  SumiDns _dns = SumiDns.cloudflare;
  String _accessKey = '';
  String _hardwareId = '';
  DateTime? _accountExpiresAt;
  bool _snowEnabled = true;
  bool _killSwitch = false;
  bool _splitTunnelEnabled = false;
  List<String> _splitTunnelPackages = const [];
  bool _syncingKey = false;
  String? _keySyncError;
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
  String get accessKey => _accessKey;
  bool get hasAccessKey => _accessKey.isNotEmpty;
  bool get hasServers => _servers.isNotEmpty;
  DateTime? get accessExpiresAt {
    if (_accountExpiresAt != null) return _accountExpiresAt;
    for (final subscription in _subscriptions) {
      if (subscription.id == keySubscriptionId) return subscription.expiresAt;
    }
    return null;
  }
  bool get snowEnabled => _snowEnabled;
  bool get killSwitch => _killSwitch;
  bool get splitTunnelEnabled => _splitTunnelEnabled;
  List<String> get splitTunnelPackages => List.unmodifiable(_splitTunnelPackages);
  bool get syncingKey => _syncingKey;
  String? get keySyncError => _keySyncError;
  String get profileUuid => selectedServer?.protocol == 'vless'
      ? selectedServer!.uuid
      : _accessKey;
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
      _accessKey = SumiAccessKey.normalize(
        await _storage.read(key: _accessKeyKey) ?? '',
      );
      if (SumiAccessKey.isValid(_accessKey)) {
        final legacyIndex = _subscriptions.indexWhere(
          (item) => item.id == keySubscriptionId,
        );
        if (legacyIndex >= 0) {
          final legacy = _subscriptions[legacyIndex];
          _subscriptions[legacyIndex] = SumiSubscription(
            id: legacy.id,
            url: 'https://sumibot.surf/sub/${Uri.encodeComponent(_accessKey)}',
            title: legacy.title,
            serverIds: legacy.serverIds,
            updatedAt: legacy.updatedAt,
            uploadBytes: legacy.uploadBytes,
            downloadBytes: legacy.downloadBytes,
            totalBytes: legacy.totalBytes,
            hasUserInfo: legacy.hasUserInfo,
            expiresAt: legacy.expiresAt,
            updateIntervalHours: legacy.updateIntervalHours,
            webPageUrl: legacy.webPageUrl,
            supportUrl: legacy.supportUrl,
            announcement: legacy.announcement,
            announcementButtonText: legacy.announcementButtonText,
            announcementButtonUrl: legacy.announcementButtonUrl,
            expireNotificationsEnabled: legacy.expireNotificationsEnabled,
            renewUrl: legacy.renewUrl,
          );
          await _storage.write(
            key: _subscriptionsKey,
            value: jsonEncode(
              _subscriptions.map((item) => item.toJson()).toList(),
            ),
          );
        }
      }
      _accessKey = '';
      await _storage.delete(key: _accessKeyKey);
      await _storage.delete(key: _accountExpiresKey);
      _accountExpiresAt =
          DateTime.tryParse(await _storage.read(key: _accountExpiresKey) ?? '')
              ?.toUtc();
      _snowEnabled = (await _storage.read(key: _snowEnabledKey)) != 'false';
      _killSwitch = (await _storage.read(key: _killSwitchKey)) == 'true';
      _splitTunnelEnabled =
          (await _storage.read(key: _splitTunnelKey)) == 'true';
      final storedPackages = await _storage.read(key: _splitPackagesKey);
      if (storedPackages != null && storedPackages.isNotEmpty) {
        try {
          final decoded = jsonDecode(storedPackages) as List<dynamic>;
          _splitTunnelPackages = decoded
              .map((item) => item.toString())
              .where((item) => item.isNotEmpty)
              .toList();
        } catch (_) {
          _splitTunnelPackages = const [];
        }
      }
      _hardwareId = await _storage.read(key: _hardwareIdKey) ?? '';
      if (_hardwareId.isEmpty) {
        _hardwareId = _generateUuidV4();
        await _storage.write(key: _hardwareIdKey, value: _hardwareId);
      }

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

  /// Validates and stores an access key, then loads its servers and metadata.
  /// Throws [VlessParseException] when the server list cannot be loaded.
  Future<void> activateAccessKey(String raw) async {
    final key = SumiAccessKey.normalize(raw);
    if (!SumiAccessKey.isValid(key)) {
      throw const VlessParseException(
        'Ключ должен быть UUID, коротким кодом доступа или ссылкой подписки. '
        'Пример: https://sumibot.surf/sub/7tbgGnYK.',
      );
    }
    if (connected) await _client.disconnect();
    final changed = key != _accessKey;
    await _storage.write(key: _accessKeyKey, value: key);
    _accessKey = key;
    _keySyncError = null;
    _lastError = null;
    if (changed) {
      _accountExpiresAt = null;
      await _storage.delete(key: _accountExpiresKey);
      final nextServers = _servers
          .where((server) => server.subscriptionId != keySubscriptionId)
          .toList();
      final nextSubscriptions = _subscriptions
          .where((subscription) => subscription.id != keySubscriptionId)
          .toList();
      var nextSelected = _selectedServerId;
      if (!nextServers.any((server) => server.id == nextSelected)) {
        nextSelected = nextServers.isEmpty ? null : nextServers.first.id;
      }
      await _persistAll(
        nextServers: nextServers,
        nextSubscriptions: nextSubscriptions,
        selectedServerId: nextSelected,
      );
      _servers = nextServers;
      _subscriptions = nextSubscriptions;
      _selectedServerId = nextSelected;
    }
    notifyListeners();
    final loaded = await syncKeyServers();
    if (!loaded) {
      throw VlessParseException(
        _keySyncError ??
            'Не удалось загрузить серверы по ключу. Повторите попытку.',
      );
    }
  }

  /// Fetches servers and subscription metadata for the stored access key.
  Future<bool> syncKeyServers() async {
    if (_accessKey.isEmpty || _syncingKey) return false;
    if (_busy || transitioning || connected) return false;
    _syncingKey = true;
    _keySyncError = null;
    notifyListeners();
    try {
      final client = SumiAccountClient(hwid: _hardwareId);
      final snapshot = await client.fetch(_accessKey);
      await _saveKeySnapshot(snapshot);
      _lastError = null;
      return true;
    } catch (error) {
      _keySyncError = _friendlyError(error);
      return false;
    } finally {
      _syncingKey = false;
      notifyListeners();
    }
  }

  Future<void> _saveKeySnapshot(SumiAccountSnapshot snapshot) async {
    SumiSubscription? previous;
    for (final item in _subscriptions) {
      if (item.id == keySubscriptionId) {
        previous = item;
        break;
      }
    }
    final imported = snapshot.servers
        .map(
          (server) => server.copyWith(
            id: '${server.id}::key',
            subscriptionId: keySubscriptionId,
          ),
        )
        .toList();
    if (imported.isEmpty) return;

    final otherServers = _servers
        .where((server) => server.subscriptionId != keySubscriptionId)
        .toList();
    var nextServers = [...otherServers, ...imported];
    if (nextServers.length > _maxSavedServers) {
      nextServers = nextServers.sublist(nextServers.length - _maxSavedServers);
    }
    final selectedStillExists =
        nextServers.any((server) => server.id == _selectedServerId);
    final nextSelectedServerId =
        selectedStillExists ? _selectedServerId : imported.first.id;

    final now = DateTime.now().toUtc();
    final totalBytes = snapshot.totalBytes ?? 0;
    final hasUserInfo = totalBytes > 0 ||
        (snapshot.uploadBytes ?? 0) > 0 ||
        (snapshot.downloadBytes ?? 0) > 0 ||
        snapshot.expiresAt != null;
    final nextSubscription = SumiSubscription(
      id: keySubscriptionId,
      url: '$keySubscriptionUrlPrefix$_accessKey',
      title: snapshot.title ?? previous?.title ?? 'SumiVPN',
      serverIds: imported.map((server) => server.id).toList(),
      updatedAt: now,
      uploadBytes: snapshot.uploadBytes ?? previous?.uploadBytes ?? 0,
      downloadBytes: snapshot.downloadBytes ?? previous?.downloadBytes ?? 0,
      totalBytes: totalBytes > 0 ? totalBytes : previous?.totalBytes ?? 0,
      hasUserInfo: hasUserInfo || (previous?.hasUserInfo ?? false),
      expiresAt: snapshot.expiresAt ?? previous?.expiresAt,
      updateIntervalHours: 6,
      webPageUrl: previous?.webPageUrl ?? 'https://t.me/sumivpnbot',
      supportUrl: previous?.supportUrl ?? 'https://t.me/sumisupport',
      announcement: snapshot.announcement ?? previous?.announcement,
      announcementButtonText: previous?.announcementButtonText,
      announcementButtonUrl: previous?.announcementButtonUrl,
      expireNotificationsEnabled: previous?.expireNotificationsEnabled ?? true,
      renewUrl: previous?.renewUrl,
    );
    final nextSubscriptions = [
      ..._subscriptions.where(
        (subscription) => subscription.id != keySubscriptionId,
      ),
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
    final expiry = snapshot.expiresAt ?? previous?.expiresAt;
    _accountExpiresAt = expiry;
    if (expiry != null) {
      await _storage.write(
        key: _accountExpiresKey,
        value: expiry.toUtc().toIso8601String(),
      );
    }
  }

  /// Re-fetches the key subscription and replaces its servers.
  Future<void> resyncAccessKey() async {
    if (connected) {
      _keySyncError = 'Отключите VPN, чтобы обновить серверы.';
      notifyListeners();
      return;
    }
    await syncKeyServers();
  }

  /// Signs out: disconnects VPN and removes the key and its servers.
  Future<void> signOut() async {
    if (_busy || transitioning) return;
    _busy = true;
    notifyListeners();
    try {
      if (connected) {
        try {
          await _client.disconnect();
        } catch (_) {
          // Continue clearing local data even if the core failed to stop.
        }
      }
      await _storage.delete(key: _accessKeyKey);
      await _storage.delete(key: _accountExpiresKey);
      await _persistAll(
        nextServers: const [],
        nextSubscriptions: const [],
        selectedServerId: null,
      );
      _accessKey = '';
      _accountExpiresAt = null;
      _servers = [];
      _subscriptions = [];
      _selectedServerId = null;
      _lastError = null;
      _keySyncError = null;
    } catch (error) {
      _lastError = _friendlyError(error);
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> setSnowEnabled(bool value) async {
    if (_snowEnabled == value) return;
    _snowEnabled = value;
    notifyListeners();
    try {
      await _storage.write(key: _snowEnabledKey, value: value ? 'true' : 'false');
    } catch (_) {
      // Keep the in-memory preference even if storage is unavailable.
    }
  }

  Future<void> setKillSwitch(bool value) async {
    if (_killSwitch == value) return;
    _killSwitch = value;
    notifyListeners();
    try {
      await _storage.write(key: _killSwitchKey, value: value ? 'true' : 'false');
    } catch (_) {
      // Keep the in-memory preference even if storage is unavailable.
    }
  }

  Future<void> setSplitTunnelEnabled(bool value) async {
    if (_splitTunnelEnabled == value) return;
    _splitTunnelEnabled = value;
    notifyListeners();
    try {
      await _storage.write(
        key: _splitTunnelKey,
        value: value ? 'true' : 'false',
      );
    } catch (_) {
      // Keep the in-memory preference even if storage is unavailable.
    }
  }

  Future<void> setSplitTunnelPackages(List<String> packages) async {
    final next = List<String>.from(packages)..sort();
    _splitTunnelPackages = next;
    notifyListeners();
    try {
      await _storage.write(
        key: _splitPackagesKey,
        value: jsonEncode(next),
      );
    } catch (_) {
      // Keep the in-memory preference even if storage is unavailable.
    }
  }

  String _generateUuidV4() {
    final random = math.Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int start, int end) => bytes
        .sublist(start, end)
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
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
          uri.scheme.toLowerCase() == 'https' &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty) {
        if (!_isSafeSubscriptionUri(uri)) {
          throw const VlessParseException(
            'Ссылка подписки должна быть публичной HTTPS-ссылкой без логина и пароля.',
          );
        }
        final alreadyImported =
            _subscriptions.any((subscription) => subscription.url == uri.toString());
        if (connected && alreadyImported) {
          throw const VlessParseException(
            'Отключите VPN перед обновлением этой подписки.',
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
        'На устройстве можно сохранить не более 256 серверов. '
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
    if (parsedServers.isEmpty) {
      throw const VlessParseException(
        'Подписка загрузилась, но в ней нет поддерживаемых конфигураций VPN.',
      );
    }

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
        'Подписка превышает лимит в 256 серверов. '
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
    final deadline = DateTime.now().add(const Duration(seconds: 30));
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
          ..headers['User-Agent'] = 'SumiVPN/$appVersion (Android)'
          ..headers['Accept'] = 'text/plain, */*;q=0.8';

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
            'Файл подписки превышает 16 МБ.',
          );
        }

        final headers = <String, String>{
          for (final entry in response.headers.entries)
            entry.key.toLowerCase(): entry.value,
        };
        if ((headers['content-type'] ?? '').toLowerCase().contains('text/html')) {
          await response.stream.drain();
          throw const VlessParseException(
            'Сервер подписки вернул веб-страницу вместо данных. '
            'Проверьте ссылку подписки или повторите попытку позже.',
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
            if (receivedBytes > _maxSubscriptionBytes) {
              throw const VlessParseException(
                'Файл подписки превышает 16 МБ.',
              );
            }
            bytes.add(chunk);
          }

          final body = utf8.decode(bytes.takeBytes(), allowMalformed: false);
          final leading = body.trimLeft().toLowerCase();
          if (leading.startsWith('<!doctype html') ||
              leading.startsWith('<html')) {
            throw const VlessParseException(
              'Сервер подписки вернул веб-страницу вместо данных. '
              'Проверьте ссылку подписки или повторите попытку позже.',
            );
          }
          return _DownloadedSubscription(body: body, headers: headers);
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
    } on SocketException {
      throw const VlessParseException(
        'Нет связи с сервером подписки. Проверьте интернет и повторите попытку.',
      );
    } on HandshakeException {
      throw const VlessParseException(
        'Не удалось установить защищённое соединение с сервером подписки.',
      );
    } on http.ClientException {
      throw const VlessParseException(
        'Нет связи с сервером подписки. Проверьте интернет и повторите попытку.',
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
    if (connected) {
      _lastError = 'Отключите VPN перед обновлением подписки.';
      notifyListeners();
      return false;
    }
    final index = _subscriptions.indexWhere((item) => item.id == id);
    if (index < 0) return false;

    final previous = _subscriptions[index];
    if (previous.url.startsWith(keySubscriptionUrlPrefix)) {
      return syncKeyServers();
    }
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
    if (_busy || transitioning || connected || _subscriptions.isEmpty) return;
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
    if (id == keySubscriptionId) return false;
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
        return subscription.copyWith(
          serverIds:
              subscription.serverIds.where((serverId) => serverId != id).toList(),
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
        // VPN permission remains mandatory even when notification permission
        // is not available on the current Android version.
      }

      final excludedApps = List<String>.from(_splitTunnelPackages);
      await _client.connect(
        SessionOptions(
          config: config,
          networkMode: NetworkMode.vpn,
          allowBypass: false,
          killSwitch: _killSwitch,
          perAppProxy: _splitTunnelEnabled && excludedApps.isNotEmpty
              ? PerAppProxyOptions(
                  mode: PerAppProxyMode.exclude,
                  packages: excludedApps,
                )
              : null,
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
    _keySyncError = null;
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
    if (error is SumiAccountException) return error.message;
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
