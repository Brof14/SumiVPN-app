import 'dart:convert';

import '../models/sumi_server.dart';

class VlessParseException implements Exception {
  const VlessParseException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Parses server share links from provider subscriptions.
/// Supported: VLESS, VMess, Trojan, Shadowsocks SIP002, Hysteria2, TUIC,
/// and SOCKS4/5. The old class name is retained for source compatibility.
class VlessUriParser {
  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static const int _maxInputBytes = 16 * 1024 * 1024;
  static const int _maxLines = 256;
  static const int _maxServers = 256;
  static const Set<String> _supportedProtocols = {
    'vless', 'vmess', 'trojan', 'ss', 'hysteria2', 'hy2', 'tuic',
    'socks', 'socks5', 'socks5h', 'socks4', 'http', 'https',
  };
  static const Set<String> _supportedTransports = {
    'tcp', 'ws', 'grpc', 'http', 'h2', 'httpupgrade', 'quic',
  };

  static List<SumiServer> parseMany(String source) {
    final trimmed = source.trim();
    if (utf8.encode(trimmed).length > _maxInputBytes) {
      throw const VlessParseException('Размер ключа или подписки превышает 16 МБ.');
    }
    final text = _decodeSubscriptionIfNeeded(trimmed)
        .replaceFirst('\uFEFF', '')
        .trim();
    if (utf8.encode(text).length > _maxInputBytes) {
      throw const VlessParseException('Размер распакованной подписки превышает 16 МБ.');
    }
    final lines = text.split(RegExp(r'[\r\n]+'));
    if (lines.length > _maxLines) {
      throw const VlessParseException('Подписка содержит слишком много строк.');
    }

    final servers = <SumiServer>[];
    final seen = <String>{};
    String? firstError;
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#') || !_isSupportedShareLine(line)) {
        continue;
      }
      try {
        final server = parse(line);
        if (!seen.add(server.id)) continue;
        if (servers.length >= _maxServers) {
          throw const VlessParseException('Подписка содержит больше 256 серверов.');
        }
        servers.add(server);
      } on VlessParseException catch (error) {
        firstError ??= error.message;
      }
    }

    if (servers.isEmpty) {
      throw VlessParseException(
        firstError ??
            'В подписке не найдено поддерживаемых серверов. Проверьте формат ссылки у провайдера.',
      );
    }
    return servers;
  }

  static bool _isSupportedShareLine(String line) {
    if (line.toLowerCase().startsWith('vless/')) return true;
    final scheme = _schemeOf(line);
    if (scheme != null && _supportedProtocols.contains(scheme)) return true;
    return RegExp(
      r'^[0-9a-fA-F-]{36}@(?:\[[0-9a-fA-F:]+\]|[^:/\s]+):\d+',
    ).hasMatch(line);
  }

  static String? _schemeOf(String source) =>
      RegExp(r'^([a-z][a-z0-9+.-]*)://', caseSensitive: false)
          .firstMatch(source.trim())
          ?.group(1)
          ?.toLowerCase();

  static SumiServer parse(String source) {
    final value = source.trim();
    final lower = value.toLowerCase();
    if (lower.startsWith('vless/') ||
        lower.startsWith('vless://') ||
        !_hasExplicitScheme(value)) {
      return _parseVless(value);
    }
    final scheme = _schemeOf(value);
    switch (scheme) {
      case 'vmess':
        return _parseVmess(value);
      case 'trojan':
        return _parseTrojan(value);
      case 'ss':
        return _parseShadowsocks(value);
      case 'hysteria2':
      case 'hy2':
        return _parseHysteria2(value);
      case 'tuic':
        return _parseTuic(value);
      case 'socks':
      case 'socks5':
      case 'socks5h':
      case 'socks4':
        return _parseSocks(value, scheme!);
      case 'http':
      case 'https':
        return _parseHttpProxy(value, scheme!);
      default:
        throw const VlessParseException('Эта ссылка использует неподдерживаемый протокол.');
    }
  }

  static bool _hasExplicitScheme(String value) =>
      RegExp(r'^[a-z][a-z0-9+.-]*://', caseSensitive: false).hasMatch(value);

  static SumiServer _parseVless(String source) {
    var value = source.trim();
    final lowerValue = value.toLowerCase();
    if (lowerValue.startsWith('vless/')) {
      value = 'vless://${value.substring('vless/'.length)}';
    } else if (!lowerValue.startsWith('vless://')) {
      value = 'vless://$value';
    }
    final uri = _parseUri(value, 'Некорректная VLESS-ссылка.');
    if (uri.scheme.toLowerCase() != 'vless' ||
        uri.host.isEmpty ||
        uri.userInfo.isEmpty) {
      throw const VlessParseException(
        'В VLESS-ссылке не хватает ID пользователя или адреса сервера.',
      );
    }
    final uuid = _decodePart(uri.userInfo);
    if (!_uuidPattern.hasMatch(uuid)) {
      throw const VlessParseException('ID пользователя в VLESS-ссылке имеет неверный формат.');
    }
    final host = _validateHost(uri.host, 'VLESS');
    final port = _readPort(uri, 'VLESS');
    final parameters = _normalizedQuery(uri);
    final security = (parameters['security'] ?? 'none').toLowerCase();
    if (!{'none', 'tls', 'reality'}.contains(security)) {
      throw const VlessParseException('Этот тип защиты VLESS пока не поддерживается.');
    }
    final transport = (parameters['type'] ?? 'tcp').toLowerCase();
    if (!_supportedTransports.contains(transport)) {
      throw const VlessParseException(
        'Транспорт VLESS не поддерживается. Доступны TCP, WS, gRPC, HTTP, HTTPUpgrade и QUIC.',
      );
    }
    final flow = parameters['flow'] ?? '';
    if (flow.isNotEmpty && flow != 'xtls-rprx-vision') {
      throw const VlessParseException('Указан неподдерживаемый VLESS flow.');
    }
    final packetEncoding = parameters['packet_encoding'];
    if (packetEncoding != null && !{'', 'packetaddr', 'xudp'}.contains(packetEncoding)) {
      throw const VlessParseException('Указан неподдерживаемый VLESS packet encoding.');
    }
    if (security == 'reality' &&
        (parameters['pbk'] ?? parameters['publickey'] ?? '').isEmpty) {
      throw const VlessParseException('В REALITY-ссылке отсутствует публичный ключ.');
    }
    return _createServer(
      protocol: 'vless',
      uri: uri,
      host: host,
      port: port,
      uuid: uuid,
      parameters: parameters,
      name: _displayName(uri, host),
      identity: uuid,
    );
  }

  static SumiServer _parseVmess(String source) {
    final uri = _parseUri(source, 'Некорректная VMess-ссылка.');
    final encoded = source.substring(source.indexOf('://') + 3).split('#').first;
    final decoded = _decodeBase64(encoded);
    if (decoded == null) {
      throw const VlessParseException('Не удалось прочитать данные VMess. Проверьте base64-ссылку.');
    }
    final dynamic jsonValue;
    try {
      jsonValue = jsonDecode(decoded);
    } on FormatException {
      throw const VlessParseException('В VMess-ссылке содержится некорректный JSON.');
    }
    if (jsonValue is! Map) {
      throw const VlessParseException('Некорректный формат VMess.');
    }
    final data = Map<String, dynamic>.from(jsonValue);
    final host = _validateHost(
      (data['add'] ?? data['address'] ?? '').toString(),
      'VMess',
    );
    final port = _readNumericPort(data['port'], 'VMess');
    final uuid = (data['id'] ?? data['uuid'] ?? '').toString().trim();
    if (!_uuidPattern.hasMatch(uuid)) {
      throw const VlessParseException('В VMess-ссылке указан некорректный UUID.');
    }
    final network = (data['net'] ?? data['network'] ?? 'tcp').toString().toLowerCase();
    if (!_supportedTransports.contains(network)) {
      throw const VlessParseException('Транспорт VMess не поддерживается.');
    }
    final tlsValue = (data['tls'] ?? '').toString().toLowerCase();
    final parameters = <String, String>{
      'type': network,
      'security': tlsValue == 'tls' || tlsValue == 'true' ? 'tls' : 'none',
      'alter_id': (data['aid'] ?? data['alterId'] ?? '0').toString(),
      'encryption': (data['scy'] ?? data['security'] ?? 'auto').toString(),
      'host': (data['host'] ?? '').toString(),
      'path': (data['path'] ?? '').toString(),
      'sni': (data['sni'] ?? data['serverName'] ?? '').toString(),
      'fp': (data['fp'] ?? '').toString(),
      'alpn': _asString(data['alpn']),
      'allowinsecure': (data['allowInsecure'] ?? data['insecure'] ?? '').toString(),
    }..removeWhere((key, value) => value.isEmpty);
    final name = (data['ps'] ?? data['name'] ?? '').toString().trim();
    return _createServer(
      protocol: 'vmess',
      uri: uri,
      host: host,
      port: port,
      uuid: uuid,
      parameters: parameters,
      name: name.isEmpty ? _displayName(uri, host) : name,
      identity: uuid,
    );
  }

  static SumiServer _parseTrojan(String source) {
    final uri = _parseUri(source, 'Некорректная Trojan-ссылка.');
    if (uri.host.isEmpty || uri.userInfo.isEmpty) {
      throw const VlessParseException('В Trojan-ссылке отсутствует пароль или адрес сервера.');
    }
    final password = _decodePart(uri.userInfo);
    if (password.isEmpty) throw const VlessParseException('В Trojan-ссылке отсутствует пароль.');
    final host = _validateHost(uri.host, 'Trojan');
    final port = _readPort(uri, 'Trojan');
    final parameters = _normalizedQuery(uri)..['security'] = 'tls';
    _copyAlias(parameters, 'sni', const ['peer', 'servername', 'server_name']);
    _copyAlias(parameters, 'allowinsecure', const ['insecure', 'allow_insecure']);
    parameters['password'] = password;
    if (!_supportedTransports.contains((parameters['type'] ?? 'tcp').toLowerCase())) {
      throw const VlessParseException('Транспорт Trojan не поддерживается.');
    }
    return _createServer(
      protocol: 'trojan', uri: uri, host: host, port: port,
      parameters: parameters, name: _displayName(uri, host), identity: password,
    );
  }

  static SumiServer _parseShadowsocks(String source) {
    var value = source.trim();
    var uri = _parseUri(value, 'Некорректная Shadowsocks-ссылка.');
    final originalFragment = uri.fragment;
    final originalQuery = uri.hasQuery ? uri.query : null;
    if (uri.host.isEmpty || uri.userInfo.isEmpty || !uri.hasPort) {
      final authority = value
          .substring(value.indexOf('://') + 3)
          .split('#').first
          .split('?').first;
      final decoded = _decodeBase64(authority);
      if (decoded == null || !decoded.contains('@')) {
        throw const VlessParseException('Не удалось прочитать адрес в Shadowsocks-ссылке.');
      }
      value = 'ss://$decoded'
          '${originalQuery == null ? '' : '?$originalQuery'}'
          '${originalFragment.isEmpty ? '' : '#$originalFragment'}';
      uri = _parseUri(value, 'Некорректная Shadowsocks-ссылка.');
    }
    final host = _validateHost(uri.host, 'Shadowsocks');
    final port = _readPort(uri, 'Shadowsocks');
    var credentials = _decodePart(uri.userInfo);
    if (!credentials.contains(':')) {
      credentials = _decodeBase64(credentials) ?? credentials;
    }
    final separator = credentials.indexOf(':');
    if (separator <= 0 || separator == credentials.length - 1) {
      throw const VlessParseException(
        'В Shadowsocks-ссылке не найдены метод шифрования и пароль.',
      );
    }
    final method = credentials.substring(0, separator).trim().toLowerCase();
    final password = credentials.substring(separator + 1);
    if (method.isEmpty || password.isEmpty) {
      throw const VlessParseException('Некорректные данные Shadowsocks.');
    }
    final parameters = _normalizedQuery(uri)
      ..['method'] = method
      ..['password'] = password;
    final plugin = parameters['plugin'];
    if (plugin?.isNotEmpty == true) {
      final pluginSeparator = plugin!.indexOf(';');
      if (pluginSeparator > 0) {
        parameters['plugin_name'] = plugin.substring(0, pluginSeparator);
        parameters['plugin_opts'] = plugin.substring(pluginSeparator + 1);
      } else {
        parameters['plugin_name'] = plugin;
      }
    }
    return _createServer(
      protocol: 'shadowsocks', uri: uri, host: host, port: port,
      parameters: parameters, name: _displayName(uri, host),
      identity: '$method:$password',
    );
  }

  static SumiServer _parseHysteria2(String source) {
    final uri = _parseUri(source, 'Некорректная Hysteria2-ссылка.');
    if (uri.host.isEmpty || uri.userInfo.isEmpty) {
      throw const VlessParseException('В Hysteria2-ссылке отсутствует пароль или адрес сервера.');
    }
    final host = _validateHost(uri.host, 'Hysteria2');
    final port = _readPort(uri, 'Hysteria2');
    final password = _decodePart(uri.userInfo);
    final parameters = _normalizedQuery(uri)
      ..['password'] = password
      ..['security'] = 'tls';
    _copyAlias(parameters, 'sni', const ['peer', 'servername', 'server_name']);
    _copyAlias(parameters, 'allowinsecure', const ['insecure', 'allow_insecure']);
    _copyAlias(parameters, 'obfs-password', const ['obfs_password']);
    if (password.isEmpty) throw const VlessParseException('В Hysteria2-ссылке отсутствует пароль.');
    return _createServer(
      protocol: 'hysteria2', uri: uri, host: host, port: port,
      parameters: parameters, name: _displayName(uri, host), identity: password,
    );
  }

  static SumiServer _parseTuic(String source) {
    final uri = _parseUri(source, 'Некорректная TUIC-ссылка.');
    if (uri.host.isEmpty || uri.userInfo.isEmpty) {
      throw const VlessParseException('В TUIC-ссылке отсутствуют учётные данные или адрес сервера.');
    }
    final host = _validateHost(uri.host, 'TUIC');
    final port = _readPort(uri, 'TUIC');
    final credentials = _decodePart(uri.userInfo);
    final separator = credentials.indexOf(':');
    if (separator <= 0 || separator == credentials.length - 1) {
      throw const VlessParseException('TUIC требует UUID и пароль в формате UUID:пароль.');
    }
    final uuid = credentials.substring(0, separator);
    final password = credentials.substring(separator + 1);
    if (!_uuidPattern.hasMatch(uuid)) {
      throw const VlessParseException('В TUIC-ссылке указан некорректный UUID.');
    }
    final parameters = _normalizedQuery(uri)
      ..['password'] = password
      ..['security'] = 'tls';
    _copyAlias(parameters, 'sni', const ['peer', 'servername', 'server_name']);
    _copyAlias(parameters, 'allowinsecure', const ['insecure', 'allow_insecure']);
    return _createServer(
      protocol: 'tuic', uri: uri, host: host, port: port, uuid: uuid,
      parameters: parameters, name: _displayName(uri, host),
      identity: '$uuid:$password',
    );
  }

  static SumiServer _parseHttpProxy(String source, String scheme) {
    final uri = _parseUri(source, 'Некорректная HTTP proxy-ссылка.');
    if (uri.host.isEmpty) {
      throw const VlessParseException('В HTTP proxy-ссылке отсутствует адрес сервера.');
    }
    final host = _validateHost(uri.host, 'HTTP proxy');
    // Dart canonicalizes explicit default ports (http:80 / https:443)
    // and may report hasPort == false. Retain the protocol default here.
    final port = uri.hasPort
        ? _readPort(uri, 'HTTP proxy')
        : scheme == 'https'
            ? 443
            : 80;
    final parameters = _normalizedQuery(uri)
      ..['security'] = scheme == 'https' ? 'tls' : 'none';
    if (uri.userInfo.isNotEmpty) {
      final credentials = _decodePart(uri.userInfo);
      final separator = credentials.indexOf(':');
      if (separator >= 0) {
        parameters['username'] = credentials.substring(0, separator);
        parameters['password'] = credentials.substring(separator + 1);
      } else {
        parameters['username'] = credentials;
      }
    }
    return _createServer(
      protocol: 'http',
      uri: uri,
      host: host,
      port: port,
      parameters: parameters,
      name: _displayName(uri, host),
      identity: '${parameters['username'] ?? ''}:${parameters['password'] ?? ''}',
    );
  }

  static SumiServer _parseSocks(String source, String scheme) {
    final uri = _parseUri(source, 'Некорректная SOCKS-ссылка.');
    if (uri.host.isEmpty) throw const VlessParseException('В SOCKS-ссылке отсутствует адрес сервера.');
    final host = _validateHost(uri.host, 'SOCKS');
    final port = _readPort(uri, 'SOCKS');
    final parameters = _normalizedQuery(uri)
      ..['version'] = scheme == 'socks4' ? '4' : '5';
    if (uri.userInfo.isNotEmpty) {
      final credentials = _decodePart(uri.userInfo);
      final separator = credentials.indexOf(':');
      if (separator >= 0) {
        parameters['username'] = credentials.substring(0, separator);
        parameters['password'] = credentials.substring(separator + 1);
      } else {
        parameters['username'] = credentials;
      }
    }
    return _createServer(
      protocol: 'socks', uri: uri, host: host, port: port,
      parameters: parameters, name: _displayName(uri, host),
      identity: '${parameters['username'] ?? ''}:${parameters['password'] ?? ''}',
    );
  }

  static Uri _parseUri(String value, String errorMessage) {
    try {
      return Uri.parse(value);
    } on FormatException {
      throw VlessParseException(errorMessage);
    }
  }

  static int _readPort(Uri uri, String protocol) {
    try {
      final port = uri.hasPort ? uri.port : 0;
      if (port < 1 || port > 65535) {
        throw VlessParseException('В $protocol-ссылке указан некорректный порт.');
      }
      return port;
    } on FormatException {
      throw VlessParseException('В $protocol-ссылке указан некорректный порт.');
    }
  }

  static int _readNumericPort(dynamic value, String protocol) {
    final port = int.tryParse(value?.toString() ?? '');
    if (port == null || port < 1 || port > 65535) {
      throw VlessParseException('В $protocol-ссылке указан некорректный порт.');
    }
    return port;
  }

  static String _validateHost(String value, String protocol) {
    final host = value.trim();
    if (host.isEmpty || host.contains(RegExp(r'[\s/@]'))) {
      throw VlessParseException('В $protocol-ссылке указан некорректный адрес сервера.');
    }
    return host;
  }

  static Map<String, String> _normalizedQuery(Uri uri) {
    final parameters = <String, String>{};
    for (final entry in uri.queryParameters.entries) {
      final key = entry.key.toLowerCase();
      var value = entry.value;
      if (const {'security', 'type', 'flow', 'udp_relay_mode'}.contains(key)) {
        value = value.toLowerCase();
      }
      parameters[key] = value;
    }
    return parameters;
  }

  static String _decodePart(String value) {
    try {
      return Uri.decodeComponent(value);
    } on FormatException {
      return value;
    }
  }

  static String? _decodeBase64(String value) {
    final compact = value.trim().replaceAll(RegExp(r'\s+'), '');
    if (compact.isEmpty) return null;
    try {
      final normalized = compact.replaceAll('-', '+').replaceAll('_', '/');
      return utf8.decode(
        base64.decode(base64.normalize(normalized)),
        allowMalformed: false,
      ).trim();
    } on FormatException {
      return null;
    }
  }

  static void _copyAlias(
    Map<String, String> target,
    String destination,
    List<String> aliases,
  ) {
    if (target[destination]?.isNotEmpty == true) return;
    for (final alias in aliases) {
      final aliasValue = target[alias];
      if (aliasValue?.isNotEmpty == true) {
        target[destination] = aliasValue!;
        return;
      }
    }
  }

  static String _asString(dynamic value) {
    if (value is List) return value.map((item) => item.toString()).join(',');
    return value?.toString() ?? '';
  }

  static String _displayName(Uri uri, String host) {
    if (uri.fragment.isNotEmpty) {
      final name = _decodePart(uri.fragment).trim();
      if (name.isNotEmpty) return name;
    }
    return host;
  }

  static SumiServer _createServer({
    required String protocol,
    required Uri uri,
    required String host,
    required int port,
    required Map<String, String> parameters,
    required String name,
    required String identity,
    String uuid = '',
  }) {
    final sorted = Map<String, String>.fromEntries(
      parameters.entries.toList()
        ..sort((left, right) => left.key.compareTo(right.key)),
    );
    final canonicalParameters = Uri(queryParameters: sorted).query;
    final id = '$protocol|$host|$port|$identity|$canonicalParameters';
    return SumiServer(
      id: id,
      name: name.isEmpty ? host : name,
      shareLink: uri.toString(),
      host: host,
      port: port,
      uuid: uuid,
      protocol: protocol,
      parameters: parameters,
    );
  }

  static String _decodeSubscriptionIfNeeded(String source) {
    if (source.isEmpty) return source;
    final lower = source.toLowerCase();
    final hasShareLink = _supportedProtocols.any(
      (scheme) => lower.contains('$scheme://') || lower.contains('$scheme/'),
    );
    if (hasShareLink) return source;
    final decoded = _decodeBase64(source);
    if (decoded == null) return source;
    final decodedLower = decoded.toLowerCase();
    final containsShareLink = _supportedProtocols.any(
      (scheme) => decodedLower.contains('$scheme://') || decodedLower.contains('$scheme/'),
    );
    return containsShareLink ? decoded : source;
  }
}
