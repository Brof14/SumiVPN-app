import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_singbox_client/flutter_singbox_client.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sumi_vpn/models/sumi_server.dart';
import 'package:sumi_vpn/services/singbox_config_builder.dart';
import 'package:sumi_vpn/services/vless_uri_parser.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'the bundled sing-box core accepts the generated VLESS TUN config',
    (tester) async {
      final client = SingboxClient();
      await client.initialize();

      try {
        final server = VlessUriParser.parse(
          'vless://00000000-0000-4000-8000-000000000001@vpn.example.com:443'
          '?security=tls&sni=cdn.example.com&fp=chrome#CI',
        );
        final config = SingBoxConfigBuilder.build(
          server: server,
          dns: SumiDns.cloudflare,
        );

        await client.checkConfig(config);
      } finally {
        await client.dispose();
      }
    },
  );
}
