import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';\nimport 'package:sumi_vpn/models/sumi_subscription.dart';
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
      expect(result.expiresAt, DateTime.fromMillisecondsSinceEpoch(
        1790951622 * 1000,
        isUtc: true,
      ));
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
  });
}
