import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../app_version.dart';
import '../models/sumi_server.dart';
import 'subscription_response_parser.dart';
import 'sumi_access_key.dart';
import 'vless_uri_parser.dart';

class SumiAccountException implements Exception {
  const SumiAccountException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Data loaded from the SumiVPN key service for one access key.
class SumiAccountSnapshot {
  const SumiAccountSnapshot({
    required this.servers,
    this.expiresAt,
    this.title,
    this.announcement,
    this.uploadBytes,
    this.downloadBytes,
    this.totalBytes,
  });

  final List<SumiServer> servers;
  final DateTime? expiresAt;
  final String? title;
  final String? announcement;
  final int? uploadBytes;
  final int? downloadBytes;
  final int? totalBytes;
}

/// Fields extracted from an arbitrary key-service JSON response.
class SumiAccountJsonFields {
  const SumiAccountJsonFields({
    required this.links,
    required this.subscriptionUrls,
    this.expiresAt,
    this.title,
    this.announcement,
    this.uploadBytes,
    this.downloadBytes,
    this.totalBytes,
  });

  final List<String> links;
  final List<String> subscriptionUrls;
  final DateTime? expiresAt;
  final String? title;
  final String? announcement;
  final int? uploadBytes;
  final int? downloadBytes;
  final int? totalBytes;
}

/// Resolves a UUID access key into VPN servers and subscription metadata.
///
/// The provider API base can be changed at build time:
/// `flutter build apk --dart-define=SUMI_API_BASE=https://api.example.com`.
/// `SUMI_PROFILE_URL` can set a complete profile URL template with `{key}`.
class SumiAccountClient {
  SumiAccountClient({
    http.Client? client,
    String? apiBase,
    this.hwid = '',
  })  : _client = client,
        _apiBase = apiBase ?? defaultApiBase;

  static const String defaultApiBase = String.fromEnvironment(
    'SUMI_API_BASE',
    defaultValue: 'https://sumibot.surf',
  );

  static const String profileUrlTemplate = String.fromEnvironment(
    'SUMI_PROFILE_URL',
    defaultValue: '',
  );

  static const Duration _requestTimeout = Duration(seconds: 15);
  static const int _maxResponseBytes = 2 * 1024 * 1024;

  final http.Client? _client;
  final String _apiBase;
  final String hwid;

  Future<SumiAccountSnapshot> fetch(String rawKey) async {
    final key = SumiAccessKey.normalize(rawKey);
    if (!SumiAccessKey.isValid(key)) {
      throw const SumiAccountException(
        'Ключ должен быть UUID, коротким кодом доступа или ссылкой подписки. '
        'Пример: https://sumibot.surf/sub/7tbgGnYK.',
      );
    }

    final headers = <String, String>{
      'Accept': 'application/json, text/plain, */*',
      'X-Access-Key': key,
      'X-API-KEY': key,
      'X-HWID': hwid,
      'X-App-Version': '$appVersion+$appBuild',
      'X-Platform': 'android',
      'User-Agent': 'SumiVPN/$appVersion (Android; sing-box)',
    };
    final baseUri = Uri.tryParse(_apiBase);
    if (baseUri == null || baseUri.host.isEmpty) {
      throw const SumiAccountException(
        'Адрес сервиса ключа настроен неверно.',
      );
    }

    _KeyHttpFailure? firstFailure;
    final links = <String>[];
    final subscriptionUrls = <String>[];
    final servers = <SumiServer>[];
    final seenServers = <String>{};
    DateTime? expiresAt;
    String? title;
    String? announcement;
    int? uploadBytes;
    int? downloadBytes;
    int? totalBytes;
    final failures = <_KeyHttpFailure>[];

    void addServers(List<SumiServer> parsed) {
      for (final server in parsed) {
        if (seenServers.add(server.id)) servers.add(server);
      }
    }

    Future<bool> collectFrom(Uri uri) async {
      try {
        final response = await _get(uri, headers);
        final body = utf8.decode(response.bodyBytes);
        Object? decoded;
        var isJson = true;
        try {
          decoded = jsonDecode(body);
        } on FormatException {
          isJson = false;
        }
        if (!isJson || decoded is String) {
          final document = SubscriptionResponseParser.parse(
            body: isJson ? (decoded as String) : body,
            headers: response.headers,
            sourceUrl: uri,
          );
          final parsed = VlessUriParser.parseMany(document.content);
          addServers(parsed);
          if (document.hasExpiryDirective) {
            expiresAt ??= document.expiresAt;
          }
          if (document.hasTitleMetadata) title ??= document.title;
          if (document.announcement != null) {
            announcement ??= document.announcement;
          }
          if (document.hasUserInfo) {
            uploadBytes ??= document.uploadBytes;
            downloadBytes ??= document.downloadBytes;
            final total = document.totalBytes;
            totalBytes ??= total > 0 ? total : null;
          }
          return true;
        }
        final fields = SumiAccountJsonParser.extract(decoded);
        links.addAll(fields.links);
        for (final url in fields.subscriptionUrls) {
          if (!subscriptionUrls.contains(url)) subscriptionUrls.add(url);
        }
        expiresAt ??= fields.expiresAt;
        title ??= fields.title;
        announcement ??= fields.announcement;
        uploadBytes ??= fields.uploadBytes;
        downloadBytes ??= fields.downloadBytes;
        totalBytes ??= fields.totalBytes;
        return fields.links.isNotEmpty || fields.subscriptionUrls.isNotEmpty;
      } on _KeyHttpFailure catch (failure) {
        failures.add(failure);
        firstFailure ??= failure;
        return false;
      } on VlessParseException catch (error) {
        failures.add(_KeyHttpFailure(null, error.message));
        return false;
      } on FormatException {
        failures.add(
          const _KeyHttpFailure(null, 'Сервис ключа вернул ответ в неизвестном формате.'),
        );
        return false;
      }
    }

    for (final uri in _profileUris(baseUri, key)) {
      await collectFrom(uri);
      addServers(_parseLinks(links));
      if (servers.isNotEmpty) break;
    }

    if (servers.isEmpty && subscriptionUrls.isNotEmpty) {
      final downloaded = await _downloadSubscriptions(
        subscriptionUrls,
        baseUri,
        headers,
      );
      addServers(downloaded.servers);
      if (servers.isNotEmpty) {
        expiresAt ??= downloaded.expiresAt;
        title ??= downloaded.title;
        uploadBytes ??= downloaded.uploadBytes;
        downloadBytes ??= downloaded.downloadBytes;
        totalBytes ??= downloaded.totalBytes;
      }
      firstFailure ??= downloaded.failure;
    }

    if (servers.isEmpty) {
      await collectFrom(_connectionListUri(baseUri));
      addServers(_parseLinks(links));
      if (servers.isEmpty && subscriptionUrls.isNotEmpty) {
        final downloaded = await _downloadSubscriptions(
          subscriptionUrls,
          baseUri,
          headers,
        );
        addServers(downloaded.servers);
        if (servers.isNotEmpty) {
          expiresAt ??= downloaded.expiresAt;
          title ??= downloaded.title;
          uploadBytes ??= downloaded.uploadBytes;
          downloadBytes ??= downloaded.downloadBytes;
          totalBytes ??= downloaded.totalBytes;
        }
      }
    }

    if (servers.isEmpty) {
      final failure = _mostRelevantFailure(failures, firstFailure);
      if (failure != null) throw SumiAccountException(failure.message);
      throw const SumiAccountException(
        'Ключ принят, но серверы не найдены. Проверьте подписку в @sumivpnbot '
        'или повторите попытку позже.',
      );
    }

    return SumiAccountSnapshot(
      servers: servers,
      expiresAt: expiresAt,
      title: title,
      announcement: announcement,
      uploadBytes: uploadBytes,
      downloadBytes: downloadBytes,
      totalBytes: totalBytes,
    );
  }

  List<Uri> _profileUris(Uri baseUri, String key) {
    if (profileUrlTemplate.isNotEmpty) {
      final uri = Uri.tryParse(
        profileUrlTemplate.replaceAll(
          '{key}',
          Uri.encodeQueryComponent(key),
        ),
      );
      if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
        return [uri];
      }
    }
    final host = baseUri.host.toLowerCase();
    if (host == 'sumibot.surf' || host.endsWith('.sumibot.surf')) {
      final encoded = Uri.encodeComponent(key);
      return [
        baseUri.resolve('/sub/$encoded'),
        baseUri.resolve('/api/sub/$encoded'),
      ];
    }
    return [baseUri.resolve('/api/v2/public/subscription/profile')];
  }

  Uri _connectionListUri(Uri baseUri) =>
      baseUri.resolve('/api/v2/public/connection/list');

  _KeyHttpFailure? _mostRelevantFailure(
    List<_KeyHttpFailure> failures,
    _KeyHttpFailure? fallback,
  ) {
    if (failures.isEmpty) return fallback;
    for (final failure in failures) {
      if (failure.status == 401 ||
          failure.status == 402 ||
          failure.status == 403 ||
          failure.status == 429) {
        return failure;
      }
    }
    for (final failure in failures) {
      if (!failure.transport) return failure;
    }
    return failures.first;
  }

  Future<http.Response> _get(Uri uri, Map<String, String> headers) async {
    final client = _client ?? http.Client();
    try {
      if (uri.scheme != 'https' || uri.host.isEmpty) {
        throw const _KeyHttpFailure(null, 'Сервис ключа должен работать по HTTPS.');
      }
      final response = await client
          .get(uri, headers: headers)
          .timeout(_requestTimeout);
      if (response.bodyBytes.length > _maxResponseBytes) {
        throw const _KeyHttpFailure(null, 'Ответ сервиса ключа слишком большой.');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw _KeyHttpFailure(
          response.statusCode,
          _messageForStatus(response.statusCode),
          code: _extractErrorCode(response),
        );
      }
      final contentType = response.headers['content-type'] ?? '';
      if (contentType.contains('text/html')) {
        throw _KeyHttpFailure(
          response.statusCode,
          'Сервис ключа вернул страницу вместо данных. Повторите попытку позже.',
        );
      }
      return response;
    } on _KeyHttpFailure {
      rethrow;
    } on TimeoutException {
      throw const _KeyHttpFailure(
        null,
        'Сервер SumiVPN не ответил вовремя. Проверьте интернет и повторите попытку.',
        transport: true,
      );
    } on SocketException {
      throw const _KeyHttpFailure(
        null,
        'Нет связи с сервером SumiVPN. Проверьте интернет и повторите попытку.',
        transport: true,
      );
    } on HandshakeException {
      throw const _KeyHttpFailure(
        null,
        'Не удалось установить защищённое соединение с сервером SumiVPN.',
        transport: true,
      );
    } on http.ClientException {
      throw const _KeyHttpFailure(
        null,
        'Нет связи с сервером SumiVPN. Проверьте интернет и повторите попытку.',
        transport: true,
      );
    } finally {
      if (_client == null) client.close();
    }
  }

  String? _extractErrorCode(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map) {
        final error = decoded['error'];
        if (error is Map && error['code'] is String) {
          return error['code'] as String;
        }
        if (decoded['code'] is String) return decoded['code'] as String;
      }
    } catch (_) {
      // Non-JSON error response.
    }
    return null;
  }

  String _messageForStatus(int status) {
    switch (status) {
      case 400:
        return 'Ключ передан в неверном формате. Проверьте его и повторите попытку.';
      case 401:
      case 403:
        return 'Ключ не принят. Проверьте ключ или получите новый в @sumivpnbot.';
      case 402:
        return 'Срок действия ключа истёк. Продлите подписку в @sumivpnbot.';
      case 404:
        return 'Ключ не найден. Проверьте ключ и повторите попытку. '
            'Если бот выдал короткий код, вставьте его целиком.';
      case 429:
        return 'Слишком много запросов. Повторите попытку через минуту.';
      case 520:
      case 521:
      case 522:
      case 523:
      case 524:
      case 525:
        return 'Сервер SumiVPN временно недоступен (HTTP $status). '
            'Это ошибка на стороне сервиса — повторите попытку позже.';
      default:
        if (status >= 500) {
          return 'Сервис ключа временно недоступен (HTTP $status). Повторите позже.';
        }
        return 'Сервис ключа вернул ошибку HTTP $status. Повторите позже.';
    }
  }

  List<SumiServer> _parseLinks(List<String> links) {
    if (links.isEmpty) return const [];
    try {
      return VlessUriParser.parseMany(links.join('\n'));
    } catch (_) {
      return const [];
    }
  }

  Future<_DownloadedKeySubscriptions> _downloadSubscriptions(
    List<String> urls,
    Uri baseUri,
    Map<String, String> headers,
  ) async {
    final servers = <SumiServer>[];
    final seen = <String>{};
    DateTime? expiresAt;
    String? title;
    int? uploadBytes;
    int? downloadBytes;
    int? totalBytes;
    _KeyHttpFailure? failure;
    var attempts = 0;
    for (final raw in urls) {
      if (attempts >= 3) break;
      final uri = Uri.tryParse(raw);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.host == baseUri.host) {
        continue;
      }
      attempts++;
      try {
        final response = await _get(uri, headers);
        final body = utf8.decode(response.bodyBytes);
        final document = SubscriptionResponseParser.parse(
          body: body,
          headers: response.headers,
          sourceUrl: uri,
        );
        final parsed = VlessUriParser.parseMany(document.content);
        for (final server in parsed) {
          if (seen.add(server.id)) servers.add(server);
        }
        if (servers.isNotEmpty) {
          expiresAt ??= document.hasExpiryDirective
              ? document.expiresAt
              : document.expiresAt;
          title ??= document.hasTitleMetadata ? document.title : null;
          if (document.hasUserInfo) {
            uploadBytes ??= document.uploadBytes;
            downloadBytes ??= document.downloadBytes;
            totalBytes ??= document.totalBytes;
          }
        }
      } on _KeyHttpFailure catch (error) {
        failure ??= error;
      } catch (_) {
        // A candidate URL may not be a subscription feed.
      }
    }
    return _DownloadedKeySubscriptions(
      servers: servers,
      expiresAt: expiresAt,
      title: title,
      uploadBytes: uploadBytes,
      downloadBytes: downloadBytes,
      totalBytes: totalBytes,
      failure: failure,
    );
  }
}

class _DownloadedKeySubscriptions {
  const _DownloadedKeySubscriptions({
    required this.servers,
    this.expiresAt,
    this.title,
    this.uploadBytes,
    this.downloadBytes,
    this.totalBytes,
    this.failure,
  });

  final List<SumiServer> servers;
  final DateTime? expiresAt;
  final String? title;
  final int? uploadBytes;
  final int? downloadBytes;
  final int? totalBytes;
  final _KeyHttpFailure? failure;
}

class _KeyHttpFailure implements Exception {
  const _KeyHttpFailure(this.status, this.message, {this.code, this.transport = false});

  final int? status;
  final String message;
  final String? code;
  final bool transport;
}

/// Extracts share links, subscription links, and metadata from provider JSON.
class SumiAccountJsonParser {
  SumiAccountJsonParser._();

  static SumiAccountJsonFields extract(Object? json) {
    final links = <String>[];
    final subscriptionUrls = <String>[];
    final expiries = <DateTime>[];
    String? title;
    String? announcement;
    int? uploadBytes;
    int? downloadBytes;
    int? totalBytes;

    void addLink(String value) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return;
      if (trimmed.contains('\n') || trimmed.contains('\r')) {
        for (final line in trimmed.split(RegExp(r'[\r\n]+'))) {
          addLink(line);
        }
        return;
      }
      if (_looksLikeShareLink(trimmed) && !links.contains(trimmed)) {
        if (links.length < 256) links.add(trimmed);
      }
    }

    void visit(Object? node, String path, int depth) {
      if (depth > 10 || node == null) return;
      if (node is String) {
        final text = node.trim();
        if (text.isEmpty) return;
        addLink(text);
        if (text.startsWith('https://') || text.startsWith('http://')) {
          if (_looksLikeSubscriptionUrl(path, text) &&
              !subscriptionUrls.contains(text)) {
            subscriptionUrls.add(text);
          }
        }
        final compact = _compactPath(path);
        final leaf = compact.split('.').last;
        if (_isExpiryKey(leaf)) {
          final parsed = _parseDateValue(text);
          if (parsed != null) expiries.add(parsed);
        }
        if (_isTitleKey(leaf) &&
            title == null &&
            text.length <= 80 &&
            !text.contains('://')) {
          title = text;
        }
        if (_isAnnouncementKey(leaf) &&
            announcement == null &&
            text.length >= 3 &&
            text.length <= 600) {
          announcement = text;
        }
        return;
      }
      if (node is num) {
        final compact = _compactPath(path);
        final leaf = compact.split('.').last;
        if (_isExpiryKey(leaf)) {
          final parsed = _parseUnixTimestamp(node.toInt());
          if (parsed != null) expiries.add(parsed);
        }
        if (leaf.contains('upload') && uploadBytes == null) {
          uploadBytes = node.toInt();
        }
        if (leaf.contains('download') && downloadBytes == null) {
          downloadBytes = node.toInt();
        }
        if ((leaf == 'total' ||
                leaf == 'totalbytes' ||
                leaf == 'total_traffic' ||
                leaf == 'limit' ||
                leaf == 'trafficlimit') &&
            totalBytes == null) {
          totalBytes = node.toInt();
        }
        return;
      }
      if (node is List) {
        for (var index = 0; index < node.length && index < 512; index++) {
          visit(node[index], path, depth + 1);
        }
        return;
      }
      if (node is Map) {
        for (final entry in node.entries) {
          final key = entry.key.toString();
          final nextPath = path.isEmpty ? key : '$path.$key';
          visit(entry.value, nextPath, depth + 1);
        }
      }
    }

    visit(json, '', 0);

    DateTime? expiresAt;
    final now = DateTime.now().toUtc();
    final future = expiries.where((date) => date.isAfter(now)).toList()..sort();
    if (future.isNotEmpty) {
      expiresAt = future.first;
    } else if (expiries.isNotEmpty) {
      expiresAt = expiries.reduce((a, b) => a.isAfter(b) ? a : b);
    }

    return SumiAccountJsonFields(
      links: List.unmodifiable(links),
      subscriptionUrls: List.unmodifiable(subscriptionUrls),
      expiresAt: expiresAt,
      title: title,
      announcement: announcement,
      uploadBytes: uploadBytes,
      downloadBytes: downloadBytes,
      totalBytes: totalBytes,
    );
  }

  static String _compactPath(String path) => path
      .toLowerCase()
      .replaceAll('_', '')
      .replaceAll('-', '');

  static bool _isExpiryKey(String compactLeaf) {
    if (!compactLeaf.contains('expire') &&
        !compactLeaf.contains('validuntil') &&
        !compactLeaf.contains('validto') &&
        !compactLeaf.contains('enddate') &&
        !compactLeaf.contains('validity')) {
      return false;
    }
    const excluded = {
      'enabled',
      'enable',
      'notifications',
      'notification',
      'notificationsenabled',
      'notify',
      'buttontext',
      'buttonurl',
      'text',
      'in',
      'after',
      'seconds',
      'days',
      'hours',
      'minutes',
      'remaining',
      'left',
      'countdown',
    };
    for (final word in excluded) {
      if (compactLeaf.contains(word)) return false;
    }
    return true;
  }

  static bool _isTitleKey(String leaf) {
    return leaf == 'title' ||
        leaf == 'name' ||
        leaf == 'planname' ||
        leaf == 'plantitle' ||
        leaf == 'subscriptionname' ||
        leaf == 'subscriptiontitle';
  }

  static bool _isAnnouncementKey(String leaf) {
    return leaf == 'announcement' ||
        leaf == 'announce' ||
        leaf == 'notice' ||
        leaf == 'message' ||
        leaf == 'subinfotext';
  }

  static bool _looksLikeShareLink(String value) {
    final lower = value.toLowerCase();
    const schemes = [
      'vless://',
      'vmess://',
      'trojan://',
      'ss://',
      'hysteria2://',
      'hy2://',
      'tuic://',
      'socks://',
      'socks5://',
      'socks4://',
      'http://',
      'https://',
    ];
    for (final scheme in schemes.take(10)) {
      if (lower.startsWith(scheme)) return true;
    }
    return false;
  }

  static bool _looksLikeSubscriptionUrl(String path, String value) {
    final compact = _compactPath(path);
    final leaf = compact.split('.').last;
    final looksLikeKey = leaf.endsWith('url') ||
        leaf.endsWith('link') ||
        leaf == 'links' ||
        leaf == 'subscription' ||
        leaf == 'subscriptionurl';
    if (!looksLikeKey) return false;
    final lower = value.toLowerCase();
    if (lower.contains('t.me/') || lower.contains('telegram')) return false;
    return lower.contains('sub') ||
        lower.contains('clash') ||
        lower.contains('profile') ||
        lower.contains('link');
  }

  static DateTime? _parseDateValue(String raw) {
    final trimmed = raw.trim();
    final numeric = int.tryParse(trimmed);
    if (numeric != null) return _parseUnixTimestamp(numeric);
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) return null;
    final utc = parsed.toUtc();
    final year = utc.year;
    if (year < 2000 || year > 2150) return null;
    return utc;
  }

  static DateTime? _parseUnixTimestamp(int value) {
    if (value <= 0) return null;
    int milliseconds;
    if (value >= 100000000000000) {
      milliseconds = value ~/ 1000;
    } else if (value >= 100000000000) {
      milliseconds = value;
    } else if (value >= 1000000000) {
      milliseconds = value * 1000;
    } else {
      return null;
    }
    final date = DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
    if (date.year < 2000 || date.year > 2150) return null;
    return date;
  }
}
