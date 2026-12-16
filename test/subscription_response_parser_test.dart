import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sumi_vpn/models/sumi_subscription.dart';
import 'package:sumi_vpn/services/subscription_response_parser.dart';

void main() {
  const sourceUrl = 'https://provider.example/sub/user-token';
  const node =
      'vless://00000000-0000-4000-8000-000000000001@fi.example.net:443#Finland';

  group('SubscriptionResponseParser', () {
    test('reads Happ-compatible response headers', () {
      final result = SubscriptionResponseParser.parse(
        body: '$node\n',
        headers: const {
          'PROFILE-TITLE': 'My plan',
          'Subscription-Userinfo':
              'upload=1048576; download=3145728; total=104857600; expire=1790951622',
          'profile-update-interval': '6',
          'profile-web-page-url': 'https://provider.example/account',
          'support-url': 'https://t.me/provider_support',
          'announce': 'Maintenance tonight',
        },
        sourceUrl: Uri.parse(sourceUrl),
      );

      expect(result.title, 'My plan');
      expect(result.uploadBytes, 1048576);
      expect(result.downloadBytes, 3145728);
      expect(result.totalBytes, 104857600);
      expect(result.hasUserInfo, isTrue);
      expect(
        result.expiresAt,
        DateTime.fromMillisecondsSinceEpoch(1790951622 * 1000, isUtc: true),
      );
      expect(result.updateIntervalHours, 6);
      expect(result.webPageUrl, 'https://provider.example/account');
      expect(result.supportUrl, 'https://t.me/provider_support');
      expect(result.announcement, 'Maintenance tonight');
      expect(result.content, node);
    });

    test('extracts metadata directives from the subscription body', () {
      final result = SubscriptionResponseParser.parse(
        body: '''
#profile-title: Finland plan
#subscription-userinfo: upload=0; download=5368709120; total=0; expire=0
#profile-update-interval: 12
#support-url: https://t.me/provider_support
$node
''',
        headers: const {},
        sourceUrl: Uri.parse(sourceUrl),
      );

      expect(result.title, 'Finland plan');
      expect(result.downloadBytes, 5368709120);
      expect(result.totalBytes, 0);
      expect(result.hasUserInfo, isTrue);
      expect(result.expiresAt, isNull);
      expect(result.updateIntervalHours, 12);
      expect(result.supportUrl, 'https://t.me/provider_support');
      expect(result.content, node);
    });

    test('decodes base64 subscription body and base64 profile title', () {
      final body = '''
#profile-title: base64:${base64.encode(utf8.encode('Финляндия'))}
$node
''';
      final encodedBody = base64.encode(utf8.encode(body));
      final result = SubscriptionResponseParser.parse(
        body: encodedBody,
        headers: const {},
        sourceUrl: Uri.parse(sourceUrl),
      );

      expect(result.title, 'Финляндия');
      expect(result.content, node);
    });

    test('uses Content-Disposition filename when profile title is absent', () {
      final result = SubscriptionResponseParser.parse(
        body: node,
        headers: const {
          'content-disposition': "attachment; filename*=UTF-8''My%20VPN",
        },
        sourceUrl: Uri.parse(sourceUrl),
      );

      expect(result.title, 'My VPN');
    });

    test('clamps provider refresh interval and ignores unsafe metadata URLs', () {
      final result = SubscriptionResponseParser.parse(
        body: node,
        headers: const {
          'profile-update-interval': '99999',
          'support-url': 'javascript:alert(1)',
          'profile-web-page-url': 'file:///etc/passwd',
        },
        sourceUrl: Uri.parse(sourceUrl),
      );

      expect(result.updateIntervalHours, 168);
      expect(result.supportUrl, isNull);
      expect(result.webPageUrl, isNull);
    });

    test('keeps content and defaults the title to the subscription host', () {
      final result = SubscriptionResponseParser.parse(
        body: node,
        headers: const {},
        sourceUrl: Uri.parse(sourceUrl),
      );

      expect(result.title, 'provider.example');
      expect(result.content, node);
      expect(result.hasUserInfo, isFalse);
      expect(result.updateIntervalHours, 24);
    });

    test('reads Happ sub-info and subscription-expiration actions', () {
      final expireAt = DateTime.now()
          .toUtc()
          .add(const Duration(days: 2))
          .millisecondsSinceEpoch ~/
          1000;
      final result = SubscriptionResponseParser.parse(
        body: node,
        headers: {
          'profile-title': 'A very long subscription title that is truncated',
          'subscription-userinfo':
              'upload=0; download=12345; total=100000; expire=$expireAt',
          'sub-info-text': 'Плановое обслуживание',
          'sub-info-button-text': 'Статус сервиса',
          'sub-info-button-link': 'https://provider.example/status',
          'sub-expire': '1',
          'sub-expire-button-link': 'https://provider.example/renew',
        },
        sourceUrl: Uri.parse(sourceUrl),
      );

      expect(result.title, 'A very long subscription title that is truncated');
      expect(result.announcement, 'Плановое обслуживание');
      expect(result.announcementButtonText, 'Статус сервиса');
      expect(result.announcementButtonUrl, 'https://provider.example/status');
      expect(result.expireNotificationsEnabled, isTrue);
      expect(result.renewUrl, 'https://provider.example/renew');

      final subscription = result.toSubscription(
        id: 'sub-1',
        url: sourceUrl,
        serverIds: const ['node-1'],
        updatedAt: DateTime.now().toUtc(),
      );
      expect(subscription.visibleAnnouncement, contains('закончится через'));
      expect(subscription.visibleAnnouncementButtonText, 'Продлить');
      expect(
        subscription.visibleAnnouncementButtonUrl,
        'https://provider.example/renew',
      );
    });

    test('honors explicit Happ disable directives for old notices', () {
      final previous = SumiSubscription(
        id: 'sub-2',
        url: sourceUrl,
        title: 'Old plan',
        serverIds: const ['old-node'],
        updatedAt: DateTime.now().toUtc(),
        announcement: 'Old announcement',
        expireNotificationsEnabled: true,
        announcementButtonText: 'Old action',
        announcementButtonUrl: 'https://provider.example/old',
        renewUrl: 'https://provider.example/old-renew',
      );
      final result = SubscriptionResponseParser.parse(
        body: '''
#sub-info-text: 0
#sub-info-button-text: 0
#sub-info-button-link: 0
#sub-expire: 0
#sub-expire-button-link: 0
$node
''',
        headers: const {},
        sourceUrl: Uri.parse(sourceUrl),
      );
      final subscription = result.toSubscription(
        id: previous.id,
        url: sourceUrl,
        serverIds: const ['new-node'],
        updatedAt: DateTime.now().toUtc(),
        previous: previous,
      );

      expect(subscription.announcement, isNull);
      expect(subscription.expireNotificationsEnabled, isFalse);
      expect(subscription.announcementButtonText, isNull);
      expect(subscription.announcementButtonUrl, isNull);
      expect(subscription.renewUrl, isNull);
    });

    test('keeps the previous title when a refresh omits title metadata', () {
      final previous = SumiSubscription(
        id: 'sub-title',
        url: sourceUrl,
        title: 'My provider plan',
        serverIds: const ['old-node'],
        updatedAt: DateTime.utc(2026, 12, 14),
      );
      final document = SubscriptionResponseParser.parse(
        body: node,
        headers: const {},
        sourceUrl: Uri.parse(sourceUrl),
      );
      final subscription = document.toSubscription(
        id: previous.id,
        url: sourceUrl,
        serverIds: const ['new-node'],
        updatedAt: DateTime.utc(2026, 12, 15),
        previous: previous,
      );

      expect(subscription.title, 'My provider plan');
    });

    test('preserves update interval when the provider omits it on refresh', () {
      final previous = SumiSubscription(
        id: 'sub-interval',
        url: sourceUrl,
        title: 'Interval plan',
        serverIds: const ['old-node'],
        updatedAt: DateTime.utc(2026, 12, 14),
        updateIntervalHours: 6,
      );
      final document = SubscriptionResponseParser.parse(
        body: node,
        headers: const {},
        sourceUrl: Uri.parse(sourceUrl),
      );
      final subscription = document.toSubscription(
        id: previous.id,
        url: sourceUrl,
        serverIds: const ['new-node'],
        updatedAt: DateTime.utc(2026, 12, 15),
        previous: previous,
      );

      expect(subscription.updateIntervalHours, 6);
    });

    test('keeps an info button URL even when its label is Продлить', () {
      final subscription = SumiSubscription(
        id: 'sub-actions',
        url: sourceUrl,
        title: 'Action plan',
        serverIds: const ['node-1'],
        updatedAt: DateTime.now().toUtc(),
        announcement: 'An information notice',
        announcementButtonText: 'Продлить',
        announcementButtonUrl: 'https://provider.example/info-action',
        expireNotificationsEnabled: true,
        expiresAt: DateTime.now().toUtc().add(const Duration(days: 14)),
        renewUrl: 'https://provider.example/renew-action',
      );

      expect(subscription.visibleAnnouncementButtonText, 'Продлить');
      expect(
        subscription.visibleAnnouncementButtonUrl,
        'https://provider.example/info-action',
      );
    });
  });
}
