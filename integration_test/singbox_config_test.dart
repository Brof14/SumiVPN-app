import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_singbox_client/flutter_singbox_client.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sumi_vpn/models/sumi_server.dart';
import 'package:sumi_vpn/services/singbox_config_builder.dart';
import 'package:sumi_vpn/services/vless_uri_parser.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'the bundled sing-box core accepts supported VLESS transports and TLS modes',
    (tester) async {
      final client = SingboxClient();
      await client.initialize();

      const links = <String>[
        'vless://00000000-0000-4000-8000-000000000001@vpn.example.com:443'
            '?security=tls&sni=cdn.example.com&fp=chrome#TLS-TCP',
        'vless://00000000-0000-4000-8000-000000000002@vpn.example.com:443'
            '?type=tcp&security=reality&pbk=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&sid=1234'
            '&sni=cdn.example.com&fp=chrome&flow=xtls-rprx-vision#REALITY',
        'vless://00000000-0000-4000-8000-000000000003@vpn.example.com:443'
            '?type=ws&security=tls&sni=cdn.example.com&fp=chrome&path=%2Fedge&host=cdn.example.com#WS',
        'vless://00000000-0000-4000-8000-000000000004@vpn.example.com:443'
            '?type=grpc&security=tls&sni=cdn.example.com&fp=chrome&serviceName=edge#GRPC',
        'vless://00000000-0000-4000-8000-000000000005@vpn.example.com:443'
            '?type=http&security=tls&sni=cdn.example.com&fp=chrome&path=%2Fedge&host=cdn.example.com#HTTP',
        'vless://00000000-0000-4000-8000-000000000006@vpn.example.com:443'
            '?type=httpupgrade&security=tls&sni=cdn.example.com&fp=chrome&path=%2Fedge&host=cdn.example.com#HTTPUpgrade',
        'vless://00000000-0000-4000-8000-000000000007@vpn.example.com:443'
            '?type=quic&security=tls&sni=cdn.example.com&fp=chrome#QUIC',
      ];

      try {
        for (final link in links) {
          final server = VlessUriParser.parse(link);
          final config = SingBoxConfigBuilder.build(
            server: server,
            dns: SumiDns.cloudflare,
          );
          await client.checkConfig(config);
        }
      } finally {
        await client.dispose();
      }
    },
  );
}
