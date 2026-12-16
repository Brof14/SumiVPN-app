import 'package:flutter_test/flutter_test.dart';
import 'package:sumi_vpn/models/sumi_server.dart';
import 'package:sumi_vpn/models/sumi_subscription.dart';

void main() {
  test('round-trips subscription metadata through encrypted-storage JSON', () {
    final updatedAt = DateTime.utc(2026, 12, 15, 12);
    final expiresAt = DateTime.utc(2026, 12, 17, 12);
    final subscription = SumiSubscription(
      id: 'sub-1',
      url: 'https://provider.example/yay/private-token',
      title: 'Winter plan',
      serverIds: const ['node-1', 'node-2'],
      updatedAt: updatedAt,
      uploadBytes: 1024,
      downloadBytes: 3072,
      totalBytes: 10240,
      hasUserInfo: true,
      expiresAt: expiresAt,
      updateIntervalHours: 6,
      webPageUrl: 'https://provider.example/account',
      supportUrl: 'https://t.me/provider_support',
      announcement: 'Scheduled maintenance',
      announcementButtonText: 'Details',
      announcementButtonUrl: 'https://provider.example/status',
      expireNotificationsEnabled: true,
      renewUrl: 'https://provider.example/renew',
    );

    final restored = SumiSubscription.fromJson(subscription.toJson());

    expect(restored.id, subscription.id);
    expect(restored.url, subscription.url);
    expect(restored.title, subscription.title);
    expect(restored.serverIds, subscription.serverIds);
    expect(restored.updatedAt, updatedAt);
    expect(restored.usedBytes, 4096);
    expect(restored.remainingBytes, 6144);
    expect(restored.usageFraction, 0.4);
    expect(restored.expiresAt, expiresAt);
    expect(restored.updateIntervalHours, 6);
    expect(restored.webPageUrl, subscription.webPageUrl);
    expect(restored.supportUrl, subscription.supportUrl);
    expect(restored.announcement, subscription.announcement);
    expect(restored.announcementButtonText, 'Details');
    expect(restored.announcementButtonUrl, subscription.announcementButtonUrl);
    expect(restored.expireNotificationsEnabled, isTrue);
    expect(restored.renewUrl, subscription.renewUrl);
  });

  test('loads legacy stored subscription data without new optional fields', () {
    final restored = SumiSubscription.fromJson({
      'id': 'legacy',
      'url': 'https://provider.example/sub/token',
      'title': 'Legacy',
      'serverIds': ['node-1'],
      'updatedAt': '2026-12-15T12:00:00.000Z',
      'uploadBytes': 0,
      'downloadBytes': 0,
      'totalBytes': 0,
      'hasUserInfo': false,
      'updateIntervalHours': 24,
    });

    expect(restored.announcementButtonText, isNull);
    expect(restored.announcementButtonUrl, isNull);
    expect(restored.expireNotificationsEnabled, isFalse);
    expect(restored.renewUrl, isNull);
  });

  test('keeps old server JSON compatible when subscription id is missing', () {
    final restored = SumiServer.fromJson({
      'id': 'legacy-node',
      'name': 'Finland',
      'shareLink': 'vless://...',
      'host': 'fi.example.net',
      'port': 443,
      'uuid': '00000000-0000-4000-8000-000000000001',
      'parameters': {'security': 'tls'},
    });

    expect(restored.subscriptionId, isNull);
    expect(restored.protocol, 'vless');
    expect(restored.name, 'Finland');
  });
}
