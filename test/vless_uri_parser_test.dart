import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sumi_vpn/models/sumi_server.dart';
import 'package:sumi_vpn/services/vless_uri_parser.dart';

void main() {
  group('VlessUriParser', () {
    test('parses a VLESS REALITY link', () {
      const link = 'vless://69edbb80-3e4b-4e08-abb5-2b02896ab0e7@vpn.example.com:443'
          '?type=tcp&security=reality&pbk=publicKey&sid=abcd&sni=www.example.com&fp=chrome'
          '#Finland';

      final server = VlessUriParser.parse(link);

      expect(server.name, 'Finland');
      expect(server.host, 'vpn.example.com');
      expect(server.port, 443);
      expect(server.uuid, '69edbb80-3e4b-4e08-abb5-2b02896ab0e7');
      expect(server.parameter('security'), 'reality');
      expect(server.parameter('pbk'), 'publicKey');
    });

    test('accepts a share link without the vless scheme', () {
      const link = '69edbb80-3e4b-4e08-abb5-2b02896ab0e7@edge.example.net:8443'
          '?type=ws&security=tls&path=%2Fedge&host=cdn.example.net#Edge';

      final server = VlessUriParser.parse(link);

      expect(server.host, 'edge.example.net');
      expect(server.port, 8443);
      expect(server.parameter('type'), 'ws');
      expect(server.name, 'Edge');
      expect(server.shareLink, startsWith('vless://'));
    });

    test('parses multiple links from a base64 subscription', () {
      const links = 'vless://69edbb80-3e4b-4e08-abb5-2b02896ab0e7@a.example:443#A\n'
          'vless://69edbb80-3e4b-4e08-abb5-2b02896ab0e7@b.example:443#B';
      final encoded = base64.encode(utf8.encode(links));

      final servers = VlessUriParser.parseMany(encoded);

      expect(servers, hasLength(2));
      expect(servers.map((server) => server.name), ['A', 'B']);
    });

    test('rejects invalid UUIDs', () {
      expect(
        () => VlessUriParser.parse('vless://not-a-uuid@vpn.example.com:443'),
        throwsA(isA<VlessParseException>()),
      );
    });

    test('rejects unsupported XHTTP rather than building a bad config', () {
      expect(
        () => VlessUriParser.parse(
          'vless://69edbb80-3e4b-4e08-abb5-2b02896ab0e7@vpn.example.com:443?type=xhttp',
        ),
        throwsA(isA<VlessParseException>()),
      );
    });
  });
}
