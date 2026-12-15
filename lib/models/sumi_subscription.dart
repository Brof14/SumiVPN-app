class SumiSubscription {
  const SumiSubscription({
    required this.id,
    required this.url,
    required this.title,
    required this.serverIds,
    required this.updatedAt,
    this.uploadBytes = 0,
    this.downloadBytes = 0,
    this.totalBytes = 0,
    this.hasUserInfo = false,
    this.expiresAt,
    this.updateIntervalHours = 24,
    this.webPageUrl,
    this.supportUrl,
    this.announcement,
    this.announcementButtonText,
    this.announcementButtonUrl,
    this.expireNotificationsEnabled = false,
    this.renewUrl,
  });

  final String id;

  /// Bearer URL. It is persisted only in Android encrypted storage.
  final String url;
  final String title;
  final List<String> serverIds;
  final DateTime updatedAt;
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
  final String? renewUrl;

  SumiSubscription copyWith({
    List<String>? serverIds,
    String? announcement,
    bool clearAnnouncement = false,
    bool? expireNotificationsEnabled,
    String? renewUrl,
  }) {
    return SumiSubscription(
      id: id,
      url: url,
      title: title,
      serverIds: serverIds ?? this.serverIds,
      updatedAt: updatedAt,
      uploadBytes: uploadBytes,
      downloadBytes: downloadBytes,
      totalBytes: totalBytes,
      hasUserInfo: hasUserInfo,
      expiresAt: expiresAt,
      updateIntervalHours: updateIntervalHours,
      webPageUrl: webPageUrl,
      supportUrl: supportUrl,
      announcement: clearAnnouncement ? null : announcement ?? this.announcement,
      announcementButtonText: announcementButtonText,
      announcementButtonUrl: announcementButtonUrl,
      expireNotificationsEnabled:
          expireNotificationsEnabled ?? this.expireNotificationsEnabled,
      renewUrl: renewUrl ?? this.renewUrl,
    );
  }

  int get usedBytes => uploadBytes + downloadBytes;
  int get remainingBytes =>
      totalBytes > 0 ? (totalBytes - usedBytes).clamp(0, totalBytes).toInt() : 0;
  bool get hasTrafficLimit => hasUserInfo && totalBytes > 0;
  bool get isExpired =>
      expiresAt != null && !expiresAt!.isAfter(DateTime.now().toUtc());
  double get usageFraction => !hasTrafficLimit
      ? 0
      : (usedBytes / totalBytes).clamp(0.0, 1.0).toDouble();

  String? get visibleAnnouncement {
    final expiry = expiresAt;
    if (expireNotificationsEnabled && expiry != null) {
      final difference = expiry.difference(DateTime.now().toUtc());
      if (difference.isNegative || difference == Duration.zero) {
        return 'Подписка закончилась.';
      }
      if (difference <= const Duration(days: 3)) {
        final days = difference.inDays;
        if (days == 0) return 'Подписка закончится менее чем через день.';
        return 'Подписка закончится через $days ${_dayWord(days)}.';
      }
    }
    return announcement;
  }

  String? get visibleAnnouncementButtonText {
    final message = visibleAnnouncement;
    if (message == null) return null;
    final expiry = expiresAt;
    if (expireNotificationsEnabled &&
        expiry != null &&
        expiry.difference(DateTime.now().toUtc()) <= const Duration(days: 3)) {
      return 'Продлить';
    }
    return announcementButtonText;
  }

  String? get visibleAnnouncementButtonUrl {
    if (visibleAnnouncementButtonText == 'Продлить') return renewUrl;
    return announcementButtonUrl;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'url': url,
        'title': title,
        'serverIds': serverIds,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'uploadBytes': uploadBytes,
        'downloadBytes': downloadBytes,
        'totalBytes': totalBytes,
        'hasUserInfo': hasUserInfo,
        'expiresAt': expiresAt?.toUtc().toIso8601String(),
        'updateIntervalHours': updateIntervalHours,
        'webPageUrl': webPageUrl,
        'supportUrl': supportUrl,
        'announcement': announcement,
        'announcementButtonText': announcementButtonText,
        'announcementButtonUrl': announcementButtonUrl,
        'expireNotificationsEnabled': expireNotificationsEnabled,
        'renewUrl': renewUrl,
      };

  factory SumiSubscription.fromJson(Map<String, dynamic> json) {
    return SumiSubscription(
      id: json['id'] as String,
      url: json['url'] as String,
      title: json['title'] as String? ?? 'Подписка',
      serverIds: (json['serverIds'] as List? ?? const [])
          .map((item) => item.toString())
          .toList(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      uploadBytes: (json['uploadBytes'] as num?)?.toInt() ?? 0,
      downloadBytes: (json['downloadBytes'] as num?)?.toInt() ?? 0,
      totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
      hasUserInfo: json['hasUserInfo'] as bool? ?? false,
      expiresAt: DateTime.tryParse(json['expiresAt'] as String? ?? '')?.toUtc(),
      updateIntervalHours:
          (json['updateIntervalHours'] as num?)?.toInt() ?? 24,
      webPageUrl: json['webPageUrl'] as String?,
      supportUrl: json['supportUrl'] as String?,
      announcement: json['announcement'] as String?,
      announcementButtonText: json['announcementButtonText'] as String?,
      announcementButtonUrl: json['announcementButtonUrl'] as String?,
      expireNotificationsEnabled:
          json['expireNotificationsEnabled'] as bool? ?? false,
      renewUrl: json['renewUrl'] as String?,
    );
  }
}

String _dayWord(int count) {
  final lastTwo = count % 100;
  final lastDigit = count % 10;
  if (lastTwo >= 11 && lastTwo <= 14) return 'дней';
  if (lastDigit == 1) return 'день';
  if (lastDigit >= 2 && lastDigit <= 4) return 'дня';
  return 'дней';
}
