import 'dart:convert';

import '../models/sumi_subscription.dart';

class ParsedSubscriptionDocument {
  const ParsedSubscriptionDocument({
    required this.content,
    required this.title,
    required this.hasTitleMetadata,
    required this.hasUpdateIntervalDirective,
    required this.hasExpiryDirective,
    required this.hasWebPageUrlDirective,
    required this.hasSupportUrlDirective,
    required this.uploadBytes,
    required this.downloadBytes,
    required this.totalBytes,
    required this.hasUserInfo,
    required this.expiresAt,
    required this.updateIntervalHours,
    required this.webPageUrl,
    required this.supportUrl,
    required this.announcement,
    required this.announcementButtonText,
    required this.announcementButtonUrl,
    required this.expireNotificationsEnabled,
    required this.hasExpireNotificationDirective,
    required this.hasAnnouncementDirective,
    required this.hasAnnouncementButtonDirective,
    required this.hasRenewUrlDirective,
    required this.renewUrl,
  });

  final String content;
  final String title;
  final bool hasTitleMetadata;
  final bool hasUpdateIntervalDirective;
  final bool hasExpiryDirective;
  final bool hasWebPageUrlDirective;
  final bool hasSupportUrlDirective;
  final int uploadBytes;
  final int downloadBytes;
  final int totalBytes;
  final bool hasUserInfo;
  final DateTime? expiresAt;
  final int updateIntervalHours;
  final String? webPageUrl;
  final String? supportUrl;
  final String? announcement;
  final String? announcementButtonText;
  final String? announcementButtonUrl;
  final bool expireNotificationsEnabled;
  final bool hasExpireNotificationDirective;
  final bool hasAnnouncementDirective;
  final bool hasAnnouncementButtonDirective;
  final bool hasRenewUrlDirective;
  final String? renewUrl;

  SumiSubscription toSubscription({
    required String id,
    required String url,
    required List<String> serverIds,
    required DateTime updatedAt,
    SumiSubscription? previous,
  }) {
    return SumiSubscription(
      id: id,
      url: url,
      title: hasTitleMetadata ? title : previous?.title ?? title,
      serverIds: serverIds,
      updatedAt: updatedAt,
      uploadBytes: hasUserInfo ? uploadBytes : previous?.uploadBytes ?? 0,
      downloadBytes:
          hasUserInfo ? downloadBytes : previous?.downloadBytes ?? 0,
      totalBytes: hasUserInfo ? totalBytes : previous?.totalBytes ?? 0,
      hasUserInfo: hasUserInfo || (previous?.hasUserInfo ?? false),
      expiresAt: hasExpiryDirective ? expiresAt : previous?.expiresAt,
      updateIntervalHours: hasUpdateIntervalDirective
          ? updateIntervalHours
          : previous?.updateIntervalHours ?? updateIntervalHours,
      webPageUrl: hasWebPageUrlDirective ? webPageUrl : previous?.webPageUrl,
      supportUrl: hasSupportUrlDirective ? supportUrl : previous?.supportUrl,
      announcement: hasAnnouncementDirective ? announcement : previous?.announcement,
      announcementButtonText: hasAnnouncementButtonDirective
          ? announcementButtonText
          : previous?.announcementButtonText,
      announcementButtonUrl: hasAnnouncementButtonDirective
          ? announcementButtonUrl
          : previous?.announcementButtonUrl,
      expireNotificationsEnabled: hasExpireNotificationDirective
          ? expireNotificationsEnabled
          : previous?.expireNotificationsEnabled ?? false,
      renewUrl: hasRenewUrlDirective ? renewUrl : previous?.renewUrl,
    );
  }
}

class SubscriptionResponseParser {
  static const _metadataKeys = {
    'profile-title',
    'subscription-userinfo',
    'profile-update-interval',
    'profile-web-page-url',
    'support-url',
    'announce',
    'sub-info-text',
    'sub-info-button-text',
    'sub-info-button-link',
    'sub-expire',
    'sub-expire-button-link',
  };

  static ParsedSubscriptionDocument parse({
    required String body,
    required Map<String, String> headers,
    required Uri sourceUrl,
  }) {
    final normalizedHeaders = <String, String>{
      for (final entry in headers.entries)
        entry.key.toLowerCase(): entry.value.trim(),
    };

    final decodedBody = _decodeBody(body);
    final directives = <String, String>{};
    final contentLines = <String>[];
    final lines = decodedBody.replaceFirst('\uFEFF', '').split(
          RegExp(r'\r?\n'),
        );

    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      final trimmed = line.trim();
      final match = RegExp(
        r'^#?\s*([a-z0-9-]+)\s*:\s*(.*)$',
        caseSensitive: false,
      ).firstMatch(trimmed);

      if (index < 10 && match != null) {
        final key = match.group(1)!.toLowerCase();
        if (_metadataKeys.contains(key)) {
          directives[key] = match.group(2)!.trim();
          continue;
        }
      }
      contentLines.add(line);
    }

    String value(String key) =>
        normalizedHeaders[key] ?? directives[key] ?? '';

    final hasAnnouncementDirective =
        normalizedHeaders.containsKey('sub-info-text') ||
        normalizedHeaders.containsKey('announce') ||
        directives.containsKey('sub-info-text') ||
        directives.containsKey('announce');
    final hasSubInfoText =
        normalizedHeaders.containsKey('sub-info-text') ||
        directives.containsKey('sub-info-text');
    final hasAnnouncementButtonDirective =
        normalizedHeaders.containsKey('sub-info-button-text') ||
        normalizedHeaders.containsKey('sub-info-button-link') ||
        directives.containsKey('sub-info-button-text') ||
        directives.containsKey('sub-info-button-link');
    final hasRenewUrlDirective =
        normalizedHeaders.containsKey('sub-expire-button-link') ||
        directives.containsKey('sub-expire-button-link');
    final hasExpireNotificationDirective =
        normalizedHeaders.containsKey('sub-expire') ||
        directives.containsKey('sub-expire');
    final hasTitleMetadata =
        normalizedHeaders.containsKey('profile-title') ||
        directives.containsKey('profile-title') ||
        normalizedHeaders.containsKey('content-disposition');
    final hasExpiryDirective = usageValue.isNotEmpty &&
        _parseUserInfo(usageValue).containsKey('expire');
    final hasWebPageUrlDirective =
        normalizedHeaders.containsKey('profile-web-page-url') ||
        directives.containsKey('profile-web-page-url');
    final hasSupportUrlDirective =
        normalizedHeaders.containsKey('support-url') ||
        directives.containsKey('support-url');
    final hasUpdateIntervalDirective =
        normalizedHeaders.containsKey('profile-update-interval') ||
        directives.containsKey('profile-update-interval');
    final titleValue = _optionalText(
          _decodeMetadataValue(value('profile-title')),
          maxLength: 128,
        ) ??
        '';
    final usageValue = value('subscription-userinfo');
    final usage = _parseUserInfo(usageValue);
    final expiresAt = usage['expire'] == null || usage['expire'] == 0
        ? null
        : _unixDate(usage['expire']!);
    final updateInterval = int.tryParse(
          value('profile-update-interval').trim(),
        ) ??
        24;

    return ParsedSubscriptionDocument(
      content: contentLines.join('\n').trim(),
      title: titleValue.isNotEmpty
          ? titleValue
          : _contentDispositionName(
                normalizedHeaders['content-disposition'] ?? '',
              ) ??
              sourceUrl.host,
      hasTitleMetadata: hasTitleMetadata,
      hasUpdateIntervalDirective: hasUpdateIntervalDirective,
      hasExpiryDirective: hasExpiryDirective,
      hasWebPageUrlDirective: hasWebPageUrlDirective,
      hasSupportUrlDirective: hasSupportUrlDirective,
      uploadBytes: usage['upload'] ?? 0,
      downloadBytes: usage['download'] ?? 0,
      totalBytes: usage['total'] ?? 0,
      hasUserInfo: usageValue.isNotEmpty,
      expiresAt: expiresAt,
      updateIntervalHours: updateInterval.clamp(1, 168).toInt(),
      webPageUrl: _optionalUrl(value('profile-web-page-url')),
      supportUrl: _optionalUrl(value('support-url')),
      announcement: _parseAnnouncement(
        hasSubInfoText ? value('sub-info-text') : value('announce'),
        maxLength: hasSubInfoText ? 200 : 2048,
      ),
      announcementButtonText: _parseAnnouncement(
        value('sub-info-button-text'),
        maxLength: 25,
      ),
      announcementButtonUrl: _optionalUrl(value('sub-info-button-link')),
      expireNotificationsEnabled: const {'1', 'true'}
          .contains(value('sub-expire').toLowerCase()),
      hasExpireNotificationDirective: hasExpireNotificationDirective,
      hasAnnouncementDirective: hasAnnouncementDirective,
      hasAnnouncementButtonDirective: hasAnnouncementButtonDirective,
      hasRenewUrlDirective: hasRenewUrlDirective,
      renewUrl: _optionalUrl(value('sub-expire-button-link')),
    );
  }

  static String _decodeBody(String source) {
    final text = source.trim();
    if (text.isEmpty ||
        RegExp(
          r'(?:vless|vmess|trojan|ss|hysteria2|hy2|tuic|wireguard|wg|socks5?|socks4)://|#(?:profile-title|subscription-userinfo|announce):',
          caseSensitive: false,
        ).hasMatch(text)) {
      return text;
    }

    final compact = text.replaceAll(RegExp(r'\s+'), '');
    if (compact.isEmpty ||
        !RegExp(r'^[a-zA-Z0-9+/_=-]+$').hasMatch(compact)) {
      return text;
    }

    try {
      final normalized = compact.replaceAll('-', '+').replaceAll('_', '/');
      final decoded = utf8.decode(
        base64.decode(base64.normalize(normalized)),
        allowMalformed: false,
      ).replaceFirst('\uFEFF', '').trim();
      if (RegExp(
        r'(?:vless|vmess|trojan|ss|hysteria2|hy2|tuic|wireguard|wg)://|#(?:profile-title|subscription-userinfo):',
        caseSensitive: false,
      ).hasMatch(decoded)) {
        return decoded;
      }
    } on FormatException {
      // The response is plain text, not a base64-encoded subscription.
    }
    return text;
  }

  static Map<String, int> _parseUserInfo(String source) {
    final values = <String, int>{};
    for (final match in RegExp(
      r'(upload|download|total|expire)\s*=\s*(\d+)',
      caseSensitive: false,
    ).allMatches(source)) {
      final value = int.tryParse(match.group(2)!);
      if (value != null) values[match.group(1)!.toLowerCase()] = value;
    }
    return values;
  }

  static DateTime? _unixDate(int value) {
    try {
      return DateTime.fromMillisecondsSinceEpoch(
        value * 1000,
        isUtc: true,
      );
    } on RangeError {
      return null;
    }
  }

  static String _decodeMetadataValue(String value) {
    final trimmed = value.trim();
    if (!trimmed.toLowerCase().startsWith('base64:')) return trimmed;
    final encoded = trimmed.substring('base64:'.length).trim();
    try {
      return utf8.decode(
        base64.decode(base64.normalize(encoded)),
        allowMalformed: false,
      ).trim();
    } on FormatException {
      return trimmed;
    }
  }

  static String? _contentDispositionName(String source) {
    if (source.isEmpty) return null;
    final extended = RegExp(
      r"filename\*\s*=\s*(?:UTF-8'')?([^;]+)",
      caseSensitive: false,
    ).firstMatch(source);
    if (extended != null) {
      final value = extended.group(1)!.trim().replaceAll('"', '');
      try {
        return Uri.decodeComponent(value);
      } on FormatException {
        return value;
      }
    }

    final regular = RegExp(
      r'filename\s*=\s*"?([^";]+)"?',
      caseSensitive: false,
    ).firstMatch(source);
    return regular?.group(1)?.trim();
  }

  static String? _parseAnnouncement(
    String value, {
    required int maxLength,
  }) {
    final decoded = _decodeMetadataValue(value);
    if (decoded.isEmpty || decoded == '0') return null;
    return _optionalText(decoded, maxLength: maxLength);
  }

  static String? _optionalUrl(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed.length > 2048) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.host.isEmpty ||
        !{'https', 'http', 'tg'}.contains(uri.scheme.toLowerCase())) {
      return null;
    }
    return trimmed;
  }

  static String? _optionalText(String value, {required int maxLength}) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    return trimmed.length > maxLength
        ? trimmed.substring(0, maxLength)
        : trimmed;
  }
}
