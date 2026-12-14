import 'dart:async';
import 'dart:convert';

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
  static const _accountIdKey = 'sumi.account_id.v1';

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  final SingboxClient _client = SingboxClient();
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  List<SumiServer> _servers = [];
  String? _selectedServerId;
  SumiDns _dns = SumiDns.cloudflare;
  String _accountId = '';
  ServiceState _serviceState = ServiceState.stopped;
  TrafficStats _trafficStats = TrafficStats.zero;
  DateTime? _connectedAt;
  Timer? _durationTicker;
  String? _lastError;
  String? _initializationError;
  String _coreVersion = '';
  bool _initializing = true;
  bool _busy = false;

  List<SumiServer> get servers => List.unmodifiable(_servers);
  SumiDns get dns => _dns;
  String get accountId => _accountId;
  ServiceState get serviceState => _serviceState;
  TrafficStats get trafficStats => _trafficStats;
  String get coreVersion => _coreVersion;
  String? get lastError => _lastError;
  String? get initializationError => _initializationError;
  bool get initializing => _initializing;
  bool get busy => _busy;
  bool get connected => _serviceState.isRunning;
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

  Future<void> initialize() async {
    _initializing = true;
    _initializationError = null;
    notifyListeners();

    try {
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
      _dns = SumiDnsDetails.fromName(await _storage.read(key: _dnsKey));
      _accountId = await _storage.read(key: _accountIdKey) ?? '';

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

    _busy = true;
    _lastError = null;
    notifyListeners();

    try {
      var content = trimmed;
      final uri = Uri.tryParse(trimmed);
      if (uri != null &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          !trimmed.contains('@')) {
        if (uri.scheme != 'https') {
          throw const VlessParseException(
            'Ссылки подписок должны использовать HTTPS.',
          );
        }

        final response = await http
            .get(
              uri,
              headers: const {'User-Agent': 'SumiVPN/1.0'},
            )
            .timeout(const Duration(seconds: 20));

        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw VlessParseException(
            'Сервер подписки вернул HTTP ${response.statusCode}.',
          );
        }
        if (response.bodyBytes.length > 2 * 1024 * 1024) {
          throw const VlessParseException('Файл подписки превышает 2 МБ.');
        }
        try {
          content = utf8.decode(response.bodyBytes).trim();
        } on FormatException {
          throw const VlessParseException(
            'Сервер подписки вернул данные в неизвестной кодировке.',
          );
        }
      }

      final parsed = VlessUriParser.parseMany(content);
      final existing = _servers.map((server) => server.id).toSet();
      final added = parsed.where((server) => !existing.contains(server.id)).toList();

      // The first imported VLESS UUID is also shown as the local account ID.
      // It is not sent to a provider and does not prove a subscription.
      if (_accountId.isEmpty && parsed.isNotEmpty) {
        _accountId = parsed.first.uuid;
        await _storage.write(key: _accountIdKey, value: _accountId);
      }

      if (added.isNotEmpty) {
        _servers = [..._servers, ...added];
        _selectedServerId ??= added.first.id;
        await _persistServers();
        await _storage.write(key: _selectedServerKey, value: _selectedServerId);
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

  Future<void> selectServer(String id) async {
    if (!_servers.any((server) => server.id == id)) return;
    if (_selectedServerId == id) return;

    _busy = true;
    notifyListeners();
    try {
      if (connected) await _client.disconnect();
      _selectedServerId = id;
      await _storage.write(key: _selectedServerKey, value: id);
    } catch (error) {
      _lastError = _friendlyError(error);
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> removeServer(String id) async {
    if (connected && _selectedServerId == id) {
      await _client.disconnect();
    }
    _servers = _servers.where((server) => server.id != id).toList();
    if (_selectedServerId == id) {
      _selectedServerId = _servers.isEmpty ? null : _servers.first.id;
    }
    await _persistServers();
    await _storage.write(key: _selectedServerKey, value: _selectedServerId);
    notifyListeners();
  }

  Future<void> setDns(SumiDns value) async {
    _dns = value;
    await _storage.write(key: _dnsKey, value: value.name);
    notifyListeners();
  }

  Future<void> saveAccountId(String value) async {
    final trimmed = value.trim();
    if (trimmed.length > 128) {
      throw const FormatException('ID аккаунта не должен превышать 128 символов.');
    }
    _accountId = trimmed;
    if (trimmed.isEmpty) {
      await _storage.delete(key: _accountIdKey);
    } else {
      await _storage.write(key: _accountIdKey, value: trimmed);
    }
    notifyListeners();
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

  Future<void> _persistServers() async {
    await _storage.write(
      key: _serversKey,
      value: jsonEncode(_servers.map((server) => server.toJson()).toList()),
    );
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
    super.dispose();
  }
}
