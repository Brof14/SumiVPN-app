import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sumi_vpn/models/sumi_server.dart';
import 'package:sumi_vpn/services/singbox_config_builder.dart';
import 'package:sumi_vpn/services/vless_uri_parser.dart';

void main() {

  test('builds native sing-box outbounds for common provider protocols', () {
    final vmess = VlessUriParser.parse(
      'vmess://${base64.encode(utf8.encode('{"add":"vmess.example.com","port":"443","id":"00000000-0000-4000-8000-000000000041","net":"ws","path":"/vmess","tls":"tls","scy":"auto"}'))}',
    );
    final vmessConfig = jsonDecode(
      SingBoxConfigBuilder.build(server: vmess, dns: SumiDns.cloudflare),
    ) as Map<String, dynamic>;
    final vmessOutbound = (vmessConfig['outbounds'] as List).first as Map;
    expect(vmessOutbound['type'], 'vmess');
    expect(vmessOutbound['security'], 'auto');
    expect((vmessOutbound['tls'] as Map)['enabled'], isTrue);
    expect((vmessOutbound['transport'] as Map)['type'], 'ws');

    final trojan = VlessUriParser.parse(
      'trojan://pass@trojan.example.com:443?type=grpc&serviceName=edge&sni=front.example.com',
    );
    final trojanConfig = jsonDecode(
      SingBoxConfigBuilder.build(server: trojan, dns: SumiDns.cloudflare),
    ) as Map<String, dynamic>;
    final trojanOutbound = (trojanConfig['outbounds'] as List).first as Map;
    expect(trojanOutbound['type'], 'trojan');
    expect(trojanOutbound['password'], 'pass');
    expect((trojanOutbound['tls'] as Map)['server_name'], 'front.example.com');
    expect((trojanOutbound['transport'] as Map)['service_name'], 'edge');

    final ss = VlessUriParser.parse(
      'ss://${base64.encode(utf8.encode('aes-128-gcm:secret'))}@ss.example.com:8388#SS',
    );
    final ssConfig = jsonDecode(
      SingBoxConfigBuilder.build(server: ss, dns: SumiDns.cloudflare),
    ) as Map<String, dynamic>;
    final ssOutbound = (ssConfig['outbounds'] as List).first as Map;
    expect(ssOutbound['type'], 'shadowsocks');
    expect(ssOutbound['method'], 'aes-128-gcm');
    expect(ssOutbound['password'], 'secret');

    final hysteria = VlessUriParser.parse(
      'hysteria2://pass@hy2.example.com:443?sni=hy2.example.com&obfs=salamander&obfs-password=hidden&up=100&down=500',
    );
    final hysteriaConfig = jsonDecode(
      SingBoxConfigBuilder.build(server: hysteria, dns: SumiDns.cloudflare),
    ) as Map<String, dynamic>;
    final hysteriaOutbound = (hysteriaConfig['outbounds'] as List).first as Map;
    expect(hysteriaOutbound['type'], 'hysteria2');
    expect(hysteriaOutbound['password'], 'pass');
    expect(hysteriaOutbound['up_mbps'], 100);
    expect((hysteriaOutbound['obfs'] as Map)['password'], 'hidden');
    expect((hysteriaOutbound['tls'] as Map)['enabled'], isTrue);

    final tuic = VlessUriParser.parse(
      'tuic://00000000-0000-4000-8000-000000000042:secret@tuic.example.com:443?sni=tuic.example.com&congestion_control=bbr',
    );
    final tuicConfig = jsonDecode(
      SingBoxConfigBuilder.build(server: tuic, dns: SumiDns.cloudflare),
    ) as Map<String, dynamic>;
    final tuicOutbound = (tuicConfig['outbounds'] as List).first as Map;
    expect(tuicOutbound['type'], 'tuic');
    expect(tuicOutbound['uuid'], '00000000-0000-4000-8000-000000000042');
    expect(tuicOutbound['password'], 'secret');
    expect(tuicOutbound['congestion_control'], 'bbr');

    final socks = VlessUriParser.parse(
      'socks5://user:pass@socks.example.com:1080',
    );
    final socksConfig = jsonDecode(
      SingBoxConfigBuilder.build(server: socks, dns: SumiDns.cloudflare),
    ) as Map<String, dynamic>;
    final socksOutbound = (socksConfig['outbounds'] as List).first as Map;
    expect(socksOutbound['type'], 'socks');
    expect(socksOutbound['version'], '5');
    expect(socksOutbound['username'], 'user');
    expect(socksOutbound['password'], 'pass');
  });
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
