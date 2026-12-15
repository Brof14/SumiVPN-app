import 'dart:convert';

import '../models/sumi_server.dart';

class VlessParseException implements Exception {
  const VlessParseException(this.message);

  final String message;

  @override
  String toString() => message;
}

class VlessUriParser {
  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}
  static const Set<String> _supportedTransports = {
    'tcp',
    'ws',
    'grpc',
    'http',
    'h2',
    'httpupgrade',
    'quic',
  };

  static List<SumiServer> parseMany(String source) {
    final trimmed = source.trim();
    if (utf8.encode(trimmed).length > _maxInputBytes) {
      throw const VlessParseException('Размер ключа или подписки превышает 2 МБ.');
    }

    final text = _decodeSubscriptionIfNeeded(trimmed).replaceFirst('\uFEFF', '').trim();
    if (utf8.encode(text).length > _maxInputBytes) {
      throw const VlessParseException('Размер распакованной подписки превышает 2 МБ.');
    }

    final lines = text.split(RegExp(r'[\r\n]+'));
    if (lines.length > _maxLines) {
      throw const VlessParseException('Подписка содержит слишком много строк.');
    }
    final servers = <SumiServer>[];
    final seen = <String>{};

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;

      final lowerLine = line.toLowerCase();
      final isVless = lowerLine.startsWith('vless://') ||
          lowerLine.startsWith('vless/') ||
          line.contains('@');
      if (!isVless) continue;

      try {
        final server = parse(line);
        if (seen.add(server.id)) {
          if (servers.length >= _maxServers) {
            throw const VlessParseException('Подписка содержит больше 64 серверов.');
          }
          servers.add(server);
        }
      } on VlessParseException {
        // A subscription may contain comments or entries for other protocols.
        // Valid VLESS entries are still imported; invalid entries are skipped.
      }
    }

    if (servers.isEmpty) {
      throw const VlessParseException(
        'Не удалось найти корректный VLESS-ключ. Проверьте ссылку и попробуйте ещё раз.',
      );
    }
    return servers;
  }

  static SumiServer parse(String source) {
    var value = source.trim();
    final lowerValue = value.toLowerCase();
    if (lowerValue.startsWith('vless/')) {
      value = 'vless://' + value.substring('vless/'.length);
    } else if (!lowerValue.startsWith('vless://')) {
      value = 'vless://$value';
    }

    final Uri uri;
    try {
      uri = Uri.parse(value);
    } on FormatException {
      throw const VlessParseException('Некорректная VLESS-ссылка.');
    }

    if (uri.scheme.toLowerCase() != 'vless' || uri.host.isEmpty || uri.userInfo.isEmpty) {
      throw const VlessParseException('В ссылке не хватает ID пользователя или адреса сервера.');
    }

    final String uuid;
    try {
      uuid = Uri.decodeComponent(uri.userInfo);
    } on FormatException {
      throw const VlessParseException('ID пользователя в VLESS-ссылке имеет неверный формат.');
    }
    if (!_uuidPattern.hasMatch(uuid)) {
      throw const VlessParseException('ID пользователя в VLESS-ссылке имеет неверный формат.');
    }

    final port = uri.hasPort ? uri.port : 0;
    if (port < 1 || port > 65535) {
      throw const VlessParseException('В VLESS-ссылке указан некорректный порт.');
    }

    final host = uri.host.trim();
    if (host.isEmpty || host.contains(RegExp(r'\s'))) {
      throw const VlessParseException('В VLESS-ссылке указан некорректный адрес сервера.');
    }

    final parameters = Map<String, String>.fromEntries(
      uri.queryParameters.entries.map(
        (entry) => MapEntry(entry.key.toLowerCase(), entry.value),
      ),
    );
    final security = (parameters['security'] ?? 'none').toLowerCase();
    if (!{'none', 'tls', 'reality'}.contains(security)) {
      throw const VlessParseException('Этот тип защиты VLESS пока не поддерживается.');
    }

    final transport = (parameters['type'] ?? 'tcp').toLowerCase();
    if (!_supportedTransports.contains(transport)) {
      throw const VlessParseException(
        'Транспорт этой ссылки не поддерживается. Доступны TCP, WS, gRPC, HTTP, HTTPUpgrade и QUIC.',
      );
    }

    final flow = parameters['flow'] ?? '';
    if (flow.isNotEmpty && flow != 'xtls-rprx-vision') {
      throw const VlessParseException('Указан неподдерживаемый VLESS flow.');
    }

    if (security == 'reality' &&
        (parameters['pbk'] ?? parameters['publickey'] ?? '').isEmpty) {
      throw const VlessParseException('В REALITY-ссылке отсутствует публичный ключ.');
    }

    String name = host;
    if (uri.fragment.isNotEmpty) {
      try {
        name = Uri.decodeComponent(uri.fragment);
      } on FormatException {
        name = uri.fragment;
      }
    }
    if (name.trim().isEmpty) name = host;

    final canonicalLink = uri.toString();
    final identityParameters = Map<String, String>.fromEntries(
      parameters.entries.toList()
        ..sort((left, right) => left.key.compareTo(right.key)),
    );
    final identityQuery = Uri(queryParameters: identityParameters).query;
    final serverId = identityQuery.isEmpty
        ? '$uuid@$host:$port'
        : '$uuid@$host:$port?$identityQuery';

    return SumiServer(
      id: serverId,
      name: name,
      shareLink: canonicalLink,
      host: host,
      port: port,
      uuid: uuid,
      parameters: parameters,
    );
  }

  static String _decodeSubscriptionIfNeeded(String source) {
    final lowerSource = source.toLowerCase();
    if (source.isEmpty ||
        lowerSource.contains('vless://') ||
        lowerSource.contains('vless/') ||
        source.contains('@')) {
      return source;
    }

    final compact = source.replaceAll(RegExp(r'\s+'), '');
    if (compact.isEmpty) return source;

    try {
      final base64Text = compact.replaceAll('-', '+').replaceAll('_', '/');
      final bytes = base64.decode(base64.normalize(base64Text));
      final decoded = utf8.decode(bytes, allowMalformed: false)
          .replaceFirst('\uFEFF', '')
          .trim();
      final lowerDecoded = decoded.toLowerCase();
      if (lowerDecoded.contains('vless://') ||
          lowerDecoded.contains('vless/') ||
          decoded.contains('@')) {
        return decoded;
      }
    } on FormatException {
      // Not a base64 subscription. parseMany will return a clear error.
    }
    return source;
  }
}
,
  );

  static const int _maxInputBytes = 2 * 1024 * 1024;
  static const int _maxLines = 256;
  static const int _maxServers = 64;

  static const Set<String> _supportedTransports = {
    'tcp',
    'ws',
    'grpc',
    'http',
    'h2',
    'httpupgrade',
    'quic',
  };

  static List<SumiServer> parseMany(String source) {
    final text = _decodeSubscriptionIfNeeded(source.trim());
    final lines = text.split(RegExp(r'[\r\n]+'));
    final servers = <SumiServer>[];
    final seen = <String>{};

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;

      final isVless = line.startsWith('vless://') ||
          line.startsWith('vless/') ||
          line.contains('@');
      if (!isVless) continue;

      try {
        final server = parse(line);
        if (seen.add(server.id)) servers.add(server);
      } on VlessParseException {
        // A subscription may contain comments or entries for other protocols.
        // Valid VLESS entries are still imported; invalid entries are skipped.
      }
    }

    if (servers.isEmpty) {
      throw const VlessParseException(
        'Не удалось найти корректный VLESS-ключ. Проверьте ссылку и попробуйте ещё раз.',
      );
    }
    return servers;
  }

  static SumiServer parse(String source) {
    var value = source.trim();
    if (value.startsWith('vless/')) {
      value = value.replaceFirst('vless/', 'vless://');
    } else if (!value.startsWith('vless://')) {
      value = 'vless://$value';
    }

    final Uri uri;
    try {
      uri = Uri.parse(value);
    } on FormatException {
      throw const VlessParseException('Некорректная VLESS-ссылка.');
    }

    if (uri.scheme != 'vless' || uri.host.isEmpty || uri.userInfo.isEmpty) {
      throw const VlessParseException('В ссылке не хватает ID пользователя или адреса сервера.');
    }

    final uuid = Uri.decodeComponent(uri.userInfo);
    if (!_uuidPattern.hasMatch(uuid)) {
      throw const VlessParseException('ID пользователя в VLESS-ссылке имеет неверный формат.');
    }

    final port = uri.hasPort ? uri.port : 0;
    if (port < 1 || port > 65535) {
      throw const VlessParseException('В VLESS-ссылке указан некорректный порт.');
    }

    final host = uri.host.trim();
    if (host.isEmpty || host.contains(RegExp(r'\s'))) {
      throw const VlessParseException('В VLESS-ссылке указан некорректный адрес сервера.');
    }

    final parameters = Map<String, String>.from(uri.queryParameters);
    final security = (parameters['security'] ?? 'none').toLowerCase();
    if (!{'none', 'tls', 'reality'}.contains(security)) {
      throw const VlessParseException('Этот тип защиты VLESS пока не поддерживается.');
    }

    final transport = (parameters['type'] ?? 'tcp').toLowerCase();
    if (!_supportedTransports.contains(transport)) {
      throw const VlessParseException(
        'Транспорт этой ссылки не поддерживается. Доступны TCP, WS, gRPC, HTTP, HTTPUpgrade и QUIC.',
      );
    }

    final flow = parameters['flow'] ?? '';
    if (flow.isNotEmpty && flow != 'xtls-rprx-vision') {
      throw const VlessParseException('Указан неподдерживаемый VLESS flow.');
    }

    if (security == 'reality' &&
        (parameters['pbk'] ?? parameters['publicKey'] ?? '').isEmpty) {
      throw const VlessParseException('В REALITY-ссылке отсутствует публичный ключ.');
    }

    String name = host;
    if (uri.fragment.isNotEmpty) {
      try {
        name = Uri.decodeComponent(uri.fragment);
      } on FormatException {
        name = uri.fragment;
      }
    }
    if (name.trim().isEmpty) name = host;

    final canonicalLink = uri.toString();
    final identityParameters = Map<String, String>.fromEntries(
      parameters.entries.toList()
        ..sort((left, right) => left.key.compareTo(right.key)),
    );
    final identityQuery = Uri(queryParameters: identityParameters).query;
    final serverId = identityQuery.isEmpty
        ? '$uuid@$host:$port'
        : '$uuid@$host:$port?$identityQuery';

    return SumiServer(
      id: serverId,
      name: name,
      shareLink: canonicalLink,
      host: host,
      port: port,
      uuid: uuid,
      parameters: parameters,
    );
  }

  static String _decodeSubscriptionIfNeeded(String source) {
    if (source.isEmpty ||
        source.contains('vless://') ||
        source.contains('vless/') ||
        source.contains('@')) {
      return source;
    }

    final compact = source.replaceAll(RegExp(r'\s+'), '');
    if (compact.isEmpty) return source;

    try {
      final bytes = base64.decode(base64.normalize(compact));
      final decoded = utf8.decode(bytes, allowMalformed: false).trim();
      if (decoded.contains('vless://') ||
          decoded.contains('vless/') ||
          decoded.contains('@')) {
        return decoded;
      }
    } on FormatException {
      // Not a base64 subscription. parseMany will return a clear error.
    }
    return source;
  }
}
