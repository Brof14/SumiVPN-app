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

  int get usedBytes => uploadBytes + downloadBytes;
  int get remainingBytes =>
      totalBytes > 0 ? (totalBytes - usedBytes).clamp(0, totalBytes).toInt() : 0;
  bool get hasTrafficLimit => hasUserInfo && totalBytes > 0;
  bool get isExpired =>
      expiresAt != null && !expiresAt!.isAfter(DateTime.now().toUtc());
  double get usageFraction => !hasTrafficLimit
      ? 0
      : (usedBytes / totalBytes).clamp(0.0, 1.0).toDouble();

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
    );
  }
}
