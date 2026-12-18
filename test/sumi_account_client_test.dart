import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sumi_vpn/services/sumi_account_client.dart';

void main() {
  const key = 'b831381d-6324-4d53-ad4f-8cda48b30811';
  const link =
      'vless://00000000-0000-4000-8000-000000000001@vpn.example.com:443'
      '?type=tcp&security=reality&pbk=publicKey&sid=abcd&sni=www.example.com&fp=chrome#Finland';
  final expiry = DateTime.utc(2026, 12, 19, 17);

  group('SumiAccountJsonParser', () {
    test('extracts share links, subscription URL, expiry, and title', () {
      final fields = SumiAccountJsonParser.extract({
        'title': 'SumiVPN',
        'expires_at': expiry.millisecondsSinceEpoch ~/ 1000,
        'subscription_url': 'https://sub.example.com/link/abc',
        'connections': [
          {'link': link},
        ],
        'upload': 1024,
        'download': 4096,
        'total': 10240,
      });

      expect(fields.links, [link]);
      expect(fields.subscriptionUrls, ['https://sub.example.com/link/abc']);
      expect(fields.expiresAt, expiry);
      expect(fields.title, 'SumiVPN');
      expect(fields.uploadBytes, 1024);
      expect(fields.downloadBytes, 4096);
      expect(fields.totalBytes, 10240);
    });

    test('ignores telegram and non-subscription links', () {
      final fields = SumiAccountJsonParser.extract({
        'support': 'https://t.me/sumivpnbot',
        'website': 'https://sumivpn.co',
        'description': 'Обычный текст без ссылок',
      });

      expect(fields.links, isEmpty);
      expect(fields.subscriptionUrls, isEmpty);
    });
  });

  group('SumiAccountClient', () {
    test('loads servers and metadata from the profile endpoint', () async {
      late http.Request captured;
      final client = SumiAccountClient(
        apiBase: 'https://panel.example.com',
        hwid: 'hw-1',
        client: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'title': 'SumiVPN',
              'expires_at': expiry.millisecondsSinceEpoch ~/ 1000,
              'connections': [
                {'link': link},
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );

      final snapshot = await client.fetch('  ${key.toUpperCase()} ');

      expect(captured.url.toString(),
          'https://panel.example.com/api/v2/public/subscription/profile');
      expect(captured.headers['X-Access-Key'], key);
      expect(captured.headers['X-API-KEY'], key);
      expect(captured.headers['X-HWID'], 'hw-1');
      expect(snapshot.servers, hasLength(1));
      expect(snapshot.servers.first.name, 'Finland');
      expect(snapshot.servers.first.host, 'vpn.example.com');
      expect(snapshot.expiresAt, expiry);
      expect(snapshot.title, 'SumiVPN');
    });


    test('loads all servers from a sumibot.surf subscription feed', () async {
      late http.Request captured;
      const secondLink =
          'vless://00000000-0000-4000-8000-000000000002@se.example.com:443'
          '?type=tcp&security=reality&pbk=publicKey&sid=abcd&sni=se.example.com&fp=chrome#Sweden';
      final feed = base64Encode(utf8.encode('$link\n$secondLink'));
      final client = SumiAccountClient(
        apiBase: 'https://sumibot.surf',
        client: MockClient((request) async {
          captured = request;
          return http.Response(
            feed,
            200,
            headers: {
              'content-type': 'text/plain; charset=utf-8',
              'subscription-userinfo':
                  'upload=0; download=1114215293; total=0; expire=1797607157',
              'profile-update-interval': '1',
            },
          );
        }),
      );

      final snapshot = await client.fetch(key);

      expect(captured.url.toString(), 'https://sumibot.surf/sub/$key');
      expect(captured.headers['X-Access-Key'], key);
      expect(captured.headers['User-Agent'], isNot(contains('sing-box')));
      expect(snapshot.servers, hasLength(2));
      expect(snapshot.servers.first.name, 'Finland');
      expect(snapshot.servers.last.name, 'Sweden');
      expect(snapshot.downloadBytes, 1114215293);
      expect(
        snapshot.expiresAt,
        DateTime.fromMillisecondsSinceEpoch(1797607157 * 1000, isUtc: true),
      );
    });

    test('accepts a full subscription URL and loads its servers', () async {
      late http.Request captured;
      final client = SumiAccountClient(
        apiBase: 'https://sumibot.surf',
        client: MockClient((request) async {
          captured = request;
          return http.Response(
            base64Encode(utf8.encode(link)),
            200,
            headers: {'content-type': 'text/plain; charset=utf-8'},
          );
        }),
      );

      final snapshot = await client.fetch(
        'https://sumibot.surf/sub/7tbgGnYK',
      );

      expect(captured.url.toString(), 'https://sumibot.surf/sub/7tbgGnYK');
      expect(captured.headers['X-Access-Key'], '7tbgGnYK');
      expect(snapshot.servers, hasLength(1));
      expect(snapshot.servers.first.name, 'Finland');
    });

    test('reports a missing key on sumibot.surf', () async {
      final client = SumiAccountClient(
        apiBase: 'https://sumibot.surf',
        client: MockClient((request) async {
          return http.Response(
            '{"success":false,"error":{"code":"NOT_FOUND"}}',
            404,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      expect(
        () => client.fetch(key),
        throwsA(
          isA<SumiAccountException>().having(
            (error) => error.message,
            'message',
            contains('Ключ не найден'),
          ),
        ),
      );
    });

    test('reports a rejected key', () async {
      final client = SumiAccountClient(
        apiBase: 'https://panel.example.com',
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'error': {'code': 'invalid_key', 'message': 'denied'},
            }),
            401,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      expect(
        () => client.fetch(key),
        throwsA(
          isA<SumiAccountException>().having(
            (error) => error.message,
            'message',
            contains('Ключ не принят'),
          ),
        ),
      );
    });

    test('reports an unavailable key service gateway error', () async {
      final client = SumiAccountClient(
        apiBase: 'https://panel.example.com',
        client: MockClient((request) async {
          return http.Response(
            'error code: 525',
            525,
            headers: {'content-type': 'text/plain'},
          );
        }),
      );

      expect(
        () => client.fetch(key),
        throwsA(
          isA<SumiAccountException>().having(
            (error) => error.message,
            'message',
            allOf(contains('HTTP 525'), contains('стороне сервиса')),
          ),
        ),
      );
    });

    test('rejects a non-UUID value before any request', () async {
      var calls = 0;
      final client = SumiAccountClient(
        apiBase: 'https://panel.example.com',
        client: MockClient((request) async {
          calls++;
          return http.Response('{}', 200);
        }),
      );

      await expectLater(
        client.fetch('not-a-uuid'),
        throwsA(isA<SumiAccountException>()),
      );
      expect(calls, 0);
    });
  });
}
