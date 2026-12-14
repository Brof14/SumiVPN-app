import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sumi_vpn/models/sumi_server.dart';
import 'package:sumi_vpn/services/singbox_config_builder.dart';
import 'package:sumi_vpn/services/vless_uri_parser.dart';

void main() {
  test('builds a sing-box TUN config for VLESS REALITY and selected DNS', () {
    final server = VlessUriParser.parse(
      'vless://69edbb80-3e4b-4e08-abb5-2b02896ab0e7@vpn.example.com:443'
      '?type=ws&security=reality&pbk=publicKey&sid=1234&sni=front.example.com'
      '&fp=chrome&path=%2Fws&host=cdn.example.com#Finland',
    );

    final config = jsonDecode(
      SingBoxConfigBuilder.build(
        server: server,
        dns: SumiDns.adguard,
      ),
    ) as Map<String, dynamic>;

    final inbound = (config['inbounds'] as List).single as Map;
    final outbound = (config['outbounds'] as List).first as Map;
    final dns = config['dns'] as Map;
    final dnsRemote = (dns['servers'] as List)[1] as Map;
    final tls = outbound['tls'] as Map;
    final reality = tls['reality'] as Map;
    final transport = outbound['transport'] as Map;

    expect(inbound['type'], 'tun');
    expect(inbound['auto_route'], isTrue);
    expect(outbound['type'], 'vless');
    expect(outbound['server'], 'vpn.example.com');
    expect(reality['public_key'], 'publicKey');
    expect(reality['short_id'], '1234');
    expect(transport['type'], 'ws');
    expect((transport['headers'] as Map)['Host'], 'cdn.example.com');
    expect(dnsRemote['server'], '94.140.14.14');
    expect((config['route'] as Map)['final'], 'proxy');
  });
}
