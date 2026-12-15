import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sumi_vpn/services/vless_uri_parser.dart';

void main() {
  group('VlessUriParser', () {
    test('parses a VLESS REALITY link', () {
      const link = 'vless://00000000-0000-4000-8000-000000000001@vpn.example.com:443'
          '?type=tcp&security=reality&pbk=publicKey&sid=abcd&sni=www.example.com&fp=chrome'
          '#Finland';

      final server = VlessUriParser.parse(link);

      expect(server.name, 'Finland');
      expect(server.host, 'vpn.example.com');
      expect(server.port, 443);
      expect(server.uuid, '00000000-0000-4000-8000-000000000001');
      expect(server.parameter('security'), 'reality');
      expect(server.parameter('pbk'), 'publicKey');
    });

    test('parses an IPv6 literal server address', () {
      const uuid = '00000000-0000-4000-8000-000000000001';
      final server = VlessUriParser.parse(
        'vless://$uuid@[2001:db8::1]:443?security=tls',
      );

      expect(server.host, '2001:db8::1');
      expect(server.port, 443);
    });

    test('accepts a share link without the vless scheme', () {
      const link = '00000000-0000-4000-8000-000000000001@edge.example.net:8443'
          '?type=ws&security=tls&path=%2Fedge&host=cdn.example.net#Edge';

      final server = VlessUriParser.parse(link);

      expect(server.host, 'edge.example.net');
      expect(server.port, 8443);
      expect(server.parameter('type'), 'ws');
      expect(server.name, 'Edge');
      expect(server.shareLink, startsWith('vless://'));
    });

    test('parses multiple links from a base64 subscription', () {
      const links = 'vless://00000000-0000-4000-8000-000000000001@a.example:443#A\n'
          'vless://00000000-0000-4000-8000-000000000001@b.example:443#B';
      final encoded = base64.encode(utf8.encode(links));

      final servers = VlessUriParser.parseMany(encoded);

      expect(servers, hasLength(2));
      expect(servers.map((server) => server.name), ['A', 'B']);
    });

    test('accepts uppercase VLESS schemes and parameter names', () {
      final server = VlessUriParser.parse(
        'VLESS://00000000-0000-4000-8000-000000000001@vpn.example.com:443'
        '?TYPE=WS&SECURITY=TLS&SERVERNAME=cdn.example.com#WS',
      );

      expect(server.parameter('type'), 'ws');
      expect(server.parameter('security'), 'tls');
      expect(server.parameter('servername'), 'cdn.example.com');
    });

    test('decodes URL-safe base64 subscriptions', () {
      const links =
          'vless://00000000-0000-4000-8000-000000000001@a.example:443#A\n'
          'vless://00000000-0000-4000-8000-000000000001@b.example:443#B';
      final encoded = base64Url.encode(utf8.encode(links)).replaceAll('=', '');

      final servers = VlessUriParser.parseMany(encoded);

      expect(servers, hasLength(2));
      expect(servers.map((server) => server.name), ['A', 'B']);
    });

    test('keeps different transports on the same endpoint as separate profiles', () {
      const uuid = '00000000-0000-4000-8000-000000000001';
      final tcp = VlessUriParser.parse(
        'vless://$uuid@vpn.example.com:443?security=tls&type=tcp#TCP',
      );
      final ws = VlessUriParser.parse(
        'vless://$uuid@vpn.example.com:443?security=tls&type=ws&path=%2Fedge#WS',
      );
      final renamedTcp = VlessUriParser.parse(
        'vless://$uuid@vpn.example.com:443?type=tcp&security=tls#Primary',
      );

      expect(tcp.id, isNot(ws.id));
      expect(tcp.id, renamedTcp.id);
    });

    test('preserves supported VLESS packet encoding parameters', () {
      const uuid = '00000000-0000-4000-8000-000000000001';
      final packetAddr = VlessUriParser.parse(
        'vless://$uuid@vpn.example.com:443?packet_encoding=packetaddr',
      );
      final xudp = VlessUriParser.parse(
        'vless://$uuid@vpn.example.com:443?packet_encoding=xudp',
      );
      final explicitlyDisabled = VlessUriParser.parse(
        'vless://$uuid@vpn.example.com:443?packet_encoding=',
      );

      expect(packetAddr.parameter('packet_encoding'), 'packetaddr');
      expect(xudp.parameter('packet_encoding'), 'xudp');
      expect(explicitlyDisabled.parameters.containsKey('packet_encoding'), isTrue);
      expect(explicitlyDisabled.parameter('packet_encoding'), '');
    });

    test('rejects unknown VLESS packet encoding values', () {
      expect(
        () => VlessUriParser.parse(
          'vless://00000000-0000-4000-8000-000000000001@vpn.example.com:443'
          '?packet_encoding=unknown',
        ),
        throwsA(isA<VlessParseException>()),
      );
    });

    test('rejects an out-of-range VLESS server port with a readable error', () {
      expect(
        () => VlessUriParser.parse(
          'vless://00000000-0000-4000-8000-000000000001@vpn.example.com:70000',
        ),
        throwsA(
          isA<VlessParseException>().having(
            (error) => error.message,
            'message',
            contains('некорректный порт'),
          ),
        ),
      );
    });

    test('rejects invalid UUIDs', () {
      expect(
        () => VlessUriParser.parse('vless://not-a-uuid@vpn.example.com:443'),
        throwsA(isA<VlessParseException>()),
      );
    });

    test('shows a useful parser error for a single invalid VLESS link', () {
      expect(
        () => VlessUriParser.parseMany(
          'vless://not-a-uuid@vpn.example.com:443',
        ),
        throwsA(
          isA<VlessParseException>().having(
            (error) => error.message,
            'message',
            contains('ID пользователя'),
          ),
        ),
      );
    });

    test('rejects unsupported XHTTP rather than building a bad config', () {
      expect(
        () => VlessUriParser.parse(
          'vless://00000000-0000-4000-8000-000000000001@vpn.example.com:443?type=xhttp',
        ),
        throwsA(isA<VlessParseException>()),
      );
    });
  });
}
