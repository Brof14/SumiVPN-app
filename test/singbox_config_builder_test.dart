import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sumi_vpn/models/sumi_server.dart';
import 'package:sumi_vpn/services/singbox_config_builder.dart';
import 'package:sumi_vpn/services/vless_uri_parser.dart';

void main() {
  test('normalizes camelCase VLESS query keys for REALITY and gRPC', () {
    final reality = VlessUriParser.parse(
      'VLESS://00000000-0000-4000-8000-000000000010@vpn.example.com:443'
      '?SECURITY=REALITY&PUBLICKEY=publicKeyValue&SHORTID=abcd'
      '&SERVERNAME=cdn.example.com&ALLOWINSECURE=true#Reality',
    );
    final realityConfig = jsonDecode(
      SingBoxConfigBuilder.build(
        server: reality,
        dns: SumiDns.cloudflare,
      ),
    ) as Map<String, dynamic>;
    final realityOutbound = (realityConfig['outbounds'] as List).first as Map;
    final realityTls = realityOutbound['tls'] as Map;
    final realityOptions = realityTls['reality'] as Map;

    expect(realityTls['server_name'], 'cdn.example.com');
    expect(realityTls['insecure'], isTrue);
    expect(realityOptions['public_key'], 'publicKeyValue');
    expect(realityOptions['short_id'], 'abcd');

    final grpc = VlessUriParser.parse(
      'vless://00000000-0000-4000-8000-000000000011@vpn.example.com:443'
      '?SECURITY=TLS&TYPE=GRPC&SERVICENAME=edge',
    );
    final grpcConfig = jsonDecode(
      SingBoxConfigBuilder.build(
        server: grpc,
        dns: SumiDns.google,
      ),
    ) as Map<String, dynamic>;
    final grpcOutbound = (grpcConfig['outbounds'] as List).first as Map;
    final grpcTransport = grpcOutbound['transport'] as Map;

    expect(grpcTransport['type'], 'grpc');
    expect(grpcTransport['service_name'], 'edge');
  });

  test('preserves explicit VLESS packet encoding in sing-box config', () {
    final server = VlessUriParser.parse(
      'vless://00000000-0000-4000-8000-000000000012@vpn.example.com:443'
      '?packet_encoding=packetaddr',
    );
    final config = jsonDecode(
      SingBoxConfigBuilder.build(
        server: server,
        dns: SumiDns.cloudflare,
      ),
    ) as Map<String, dynamic>;
    final outbound = (config['outbounds'] as List).first as Map;

    expect(outbound['packet_encoding'], 'packetaddr');
  });

  test('builds a sing-box TUN config for VLESS REALITY and selected DNS', () {
    final server = VlessUriParser.parse(
      'vless://00000000-0000-4000-8000-000000000001@vpn.example.com:443'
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
