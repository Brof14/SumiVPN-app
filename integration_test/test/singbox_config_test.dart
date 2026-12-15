import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_singbox_client/flutter_singbox_client.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sumi_vpn/models/sumi_server.dart';
import 'package:sumi_vpn/services/singbox_config_builder.dart';
import 'package:sumi_vpn/services/vless_uri_parser.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'the bundled sing-box core accepts the primary Sumi VLESS configurations',
    (tester) async {
      final client = SingboxClient();

      try {
        // Keep the native smoke-test deliberately small. The unit tests cover
        // the complete transport matrix; this verifies the actual Android
        // libbox runtime and the two primary VLESS security modes.
        debugPrint('Sumi native test: initializing sing-box');
        await client.initialize().timeout(const Duration(seconds: 45));
        final coreVersion = await client.getCoreVersion()
            .timeout(const Duration(seconds: 15));
        debugPrint('Sumi native test: sing-box $coreVersion ready');

        const links = <String>[
          'vless://00000000-0000-4000-8000-000000000001@vpn.example.com:443'
              '?type=tcp&security=tls&sni=cdn.example.com&fp=chrome#TLS-TCP',
          'vless://00000000-0000-4000-8000-000000000002@vpn.example.com:443'
              '?type=tcp&security=reality&pbk=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'
              '&sid=1234&sni=cdn.example.com&fp=chrome&flow=xtls-rprx-vision#REALITY',
          'vless://00000000-0000-4000-8000-000000000003@vpn.example.com:443'
              '?type=ws&security=tls&sni=cdn.example.com&fp=chrome&path=%2Fedge'
              '&host=cdn.example.com#WS',
        ];

        for (final link in links) {
          final server = VlessUriParser.parse(link);
          final config = SingBoxConfigBuilder.build(
            server: server,
            dns: SumiDns.cloudflare,
          );
          debugPrint('Sumi native test: validating ${server.parameter('security')}/${server.parameter('type')}');
          await client.checkConfig(config).timeout(const Duration(seconds: 45));
        }

        debugPrint('Sumi native test: all configs accepted');
      } finally {
        await client.dispose().timeout(const Duration(seconds: 15));
      }
    },
  );
}
