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

    test('parses a mixed provider subscription with supported protocols', () {
      const vmessJson =
          '{"v":"2","ps":"VMess node","add":"vmess.example.com","port":"443",'
          '"id":"00000000-0000-4000-8000-000000000021","aid":"0","scy":"auto",'
          '"net":"ws","type":"none","host":"cdn.example.com","path":"/vmess",'
          '"tls":"tls","sni":"cdn.example.com"}';
      final vmess = 'vmess://${base64.encode(utf8.encode(vmessJson))}';
      final ssUserInfo = base64.encode(utf8.encode('aes-128-gcm:secret'));
      final ss = 'ss://$ssUserInfo@ss.example.com:8388#Shadowsocks';
      final legacySs = 'ss://${base64.encode(utf8.encode('aes-128-gcm:legacy@legacy-ss.example.com:8389'))}';
      const trojan =
          'trojan://trojan-pass@trojan.example.com:443?security=tls&sni=front.example.com&type=ws&path=%2Fedge#Trojan';
      const hysteria =
          'hysteria2://hy2-pass@hy2.example.com:443?sni=hy2.example.com&obfs=salamander&obfs-password=obfs-pass#Hysteria';
      const tuic =
          'tuic://00000000-0000-4000-8000-000000000022:tuic-pass@tuic.example.com:443?sni=tuic.example.com&congestion_control=bbr#TUIC';
      const socks = 'socks5://user:pass@socks.example.com:1080#SOCKS';
      const vless =
          'vless://00000000-0000-4000-8000-000000000023@fi.example.com:443#VLESS';

      final servers = VlessUriParser.parseMany(
        [vmess, ss, legacySs, trojan, hysteria, tuic, socks, vless].join('\n'),
      );

      expect(servers.map((server) => server.protocol), [
        'vmess', 'shadowsocks', 'shadowsocks', 'trojan',
        'hysteria2', 'tuic', 'socks', 'vless',
      ]);
      expect(servers.first.name, 'VMess node');
      expect(servers.first.parameter('path'), '/vmess');
      expect(servers[1].parameter('method'), 'aes-128-gcm');
      expect(servers[1].parameter('password'), 'secret');
      expect(servers[2].host, 'legacy-ss.example.com');
      expect(servers[2].parameter('password'), 'legacy');
      expect(servers[3].parameter('password'), 'trojan-pass');
      expect(servers[4].parameter('obfs'), 'salamander');
      expect(servers[5].uuid, '00000000-0000-4000-8000-000000000022');
      expect(servers[5].parameter('password'), 'tuic-pass');
      expect(servers[6].parameter('version'), '5');
      expect(servers[6].parameter('username'), 'user');
    });

    test('parses a sing-box JSON subscription config', () {
      final config = jsonEncode({
        'log': {'level': 'warn'},
        'outbounds': [
          {'type': 'selector', 'tag': 'proxy', 'outbounds': ['auto']},
          {
            'type': 'vless',
            'tag': '🇫🇮 Финляндия',
            'server': 'fi.example.com',
            'server_port': 443,
            'uuid': '00000000-0000-4000-8000-000000000041',
            'flow': 'xtls-rprx-vision',
            'tls': {
              'enabled': true,
              'server_name': 'fi.example.com',
              'reality': {
                'enabled': true,
                'public_key': 'publicKey',
                'short_id': 'abcd',
              },
              'utls': {'enabled': true, 'fingerprint': 'chrome'},
            },
          },
          {
            'type': 'vless',
            'tag': 'WS server',
            'server': 'ws.example.com',
            'server_port': 8443,
            'uuid': '00000000-0000-4000-8000-000000000042',
            'tls': {'enabled': true, 'server_name': 'ws.example.com'},
            'transport': {
              'type': 'ws',
              'path': '/edge',
              'headers': {'Host': 'cdn.example.com'},
            },
          },
          {'type': 'direct', 'tag': 'direct'},
        ],
      });

      final servers = VlessUriParser.parseMany(config);

      expect(servers, hasLength(2));
      final reality = servers.first;
      expect(reality.protocol, 'vless');
      expect(reality.name, '🇫🇮 Финляндия');
      expect(reality.host, 'fi.example.com');
      expect(reality.port, 443);
      expect(reality.uuid, '00000000-0000-4000-8000-000000000041');
      expect(reality.parameter('security'), 'reality');
      expect(reality.parameter('pbk'), 'publicKey');
      expect(reality.parameter('sid'), 'abcd');
      expect(reality.parameter('sni'), 'fi.example.com');
      expect(reality.parameter('fp'), 'chrome');
      expect(reality.parameter('flow'), 'xtls-rprx-vision');
      final ws = servers.last;
      expect(ws.parameter('type'), 'ws');
      expect(ws.parameter('path'), '/edge');
      expect(ws.parameter('host'), 'cdn.example.com');
      expect(ws.parameter('security'), 'tls');
    });

    test('decodes a base64 subscription containing multiple protocols', () {
      const vless =
          'vless://00000000-0000-4000-8000-000000000031@a.example:443#A';
      const trojan = 'trojan://secret@b.example:443#B';
      final encoded = base64Url
          .encode(utf8.encode('$vless\n$trojan'))
          .replaceAll('=', '');

      final servers = VlessUriParser.parseMany(encoded);

      expect(servers.map((server) => server.protocol), ['vless', 'trojan']);
    });
  });
}
