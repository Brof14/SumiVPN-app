import 'package:flutter/foundation.dart';
import 'package:flutter_singbox_client/flutter_singbox_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sumi_vpn/models/sumi_server.dart';
import 'package:sumi_vpn/services/singbox_config_builder.dart';
import 'package:sumi_vpn/services/vless_uri_parser.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'the bundled Android sing-box core accepts supported VLESS configurations',
    (tester) async {
      final client = SingboxClient();

      try {
        debugPrint('Sumi native test: initializing sing-box');
        await client.initialize().timeout(const Duration(seconds: 45));
        final coreVersion = await client
            .getCoreVersion()
            .timeout(const Duration(seconds: 15));
        debugPrint('Sumi native test: sing-box $coreVersion ready');

        const requireStableCore = bool.fromEnvironment(
          'REQUIRE_STABLE_SINGBOX_CORE',
          defaultValue: false,
        );
        final normalizedVersion = coreVersion.trim().toLowerCase();
        final isStableSemver = RegExp(r'^\\d+\\.\\d+\\.\\d+
        const cases = <({String label, String link, SumiDns dns})>[
          (
            label: 'VLESS TLS / TCP',
            link: 'vless://00000000-0000-4000-8000-000000000001@vpn.example.com:443?type=tcp&security=tls&sni=cdn.example.com&fp=chrome#TLS-TCP',
            dns: SumiDns.cloudflare,
          ),
          (
            label: 'VLESS REALITY / Vision',
            link: 'vless://00000000-0000-4000-8000-000000000002@vpn.example.com:443?type=tcp&security=reality&pbk=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&sid=1234&sni=cdn.example.com&fp=chrome&flow=xtls-rprx-vision#REALITY',
            dns: SumiDns.google,
          ),
          (
            label: 'VLESS TLS / WebSocket',
            link: 'vless://00000000-0000-4000-8000-000000000003@vpn.example.com:443?type=ws&security=tls&sni=cdn.example.com&fp=chrome&path=%2Fedge&host=cdn.example.com#WS',
            dns: SumiDns.adguard,
          ),
          (
            label: 'VLESS TLS / gRPC',
            link: 'vless://00000000-0000-4000-8000-000000000004@vpn.example.com:443?type=grpc&security=tls&sni=cdn.example.com&serviceName=edge',
            dns: SumiDns.cloudflare,
          ),
          (
            label: 'VLESS TLS / HTTPUpgrade',
            link: 'vless://00000000-0000-4000-8000-000000000005@vpn.example.com:443?type=httpupgrade&security=tls&sni=cdn.example.com&path=%2Fupgrade&host=cdn.example.com',
            dns: SumiDns.google,
          ),
          (
            label: 'VLESS TLS / HTTP',
            link: 'vless://00000000-0000-4000-8000-000000000006@vpn.example.com:443?type=http&security=tls&sni=cdn.example.com&path=%2Fedge&host=cdn.example.com',
            dns: SumiDns.adguard,
          ),
          (
            label: 'VLESS TLS / QUIC',
            link: 'vless://00000000-0000-4000-8000-000000000007@vpn.example.com:443?type=quic&security=tls&sni=cdn.example.com',
            dns: SumiDns.cloudflare,
          ),
        ];

        for (final item in cases) {
          final server = VlessUriParser.parse(item.link);
          final config = SingBoxConfigBuilder.build(
            server: server,
            dns: item.dns,
          );
          debugPrint('Sumi native test: validating ${item.label}');
          await client.checkConfig(config).timeout(const Duration(seconds: 45));
        }

        debugPrint('Sumi native test: all configurations accepted');
      } finally {
        await client.dispose().timeout(const Duration(seconds: 15));
      }
    },
  );
}
)
            .hasMatch(normalizedVersion);
        final isPrerelease = normalizedVersion.contains('alpha') ||
            normalizedVersion.contains('beta') ||
            normalizedVersion.contains('rc') ||
            normalizedVersion.contains('dev');
        if (requireStableCore && (!isStableSemver || isPrerelease)) {
          throw StateError(
            'Release requires a stable sing-box semantic version; '
            'found "$coreVersion".',
          );
        }

        const cases = <({String label, String link, SumiDns dns})>[
          (
            label: 'VLESS TLS / TCP',
            link: 'vless://00000000-0000-4000-8000-000000000001@vpn.example.com:443?type=tcp&security=tls&sni=cdn.example.com&fp=chrome#TLS-TCP',
            dns: SumiDns.cloudflare,
          ),
          (
            label: 'VLESS REALITY / Vision',
            link: 'vless://00000000-0000-4000-8000-000000000002@vpn.example.com:443?type=tcp&security=reality&pbk=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&sid=1234&sni=cdn.example.com&fp=chrome&flow=xtls-rprx-vision#REALITY',
            dns: SumiDns.google,
          ),
          (
            label: 'VLESS TLS / WebSocket',
            link: 'vless://00000000-0000-4000-8000-000000000003@vpn.example.com:443?type=ws&security=tls&sni=cdn.example.com&fp=chrome&path=%2Fedge&host=cdn.example.com#WS',
            dns: SumiDns.adguard,
          ),
          (
            label: 'VLESS TLS / gRPC',
            link: 'vless://00000000-0000-4000-8000-000000000004@vpn.example.com:443?type=grpc&security=tls&sni=cdn.example.com&serviceName=edge',
            dns: SumiDns.cloudflare,
          ),
          (
            label: 'VLESS TLS / HTTPUpgrade',
            link: 'vless://00000000-0000-4000-8000-000000000005@vpn.example.com:443?type=httpupgrade&security=tls&sni=cdn.example.com&path=%2Fupgrade&host=cdn.example.com',
            dns: SumiDns.google,
          ),
          (
            label: 'VLESS TLS / HTTP',
            link: 'vless://00000000-0000-4000-8000-000000000006@vpn.example.com:443?type=http&security=tls&sni=cdn.example.com&path=%2Fedge&host=cdn.example.com',
            dns: SumiDns.adguard,
          ),
          (
            label: 'VLESS TLS / QUIC',
            link: 'vless://00000000-0000-4000-8000-000000000007@vpn.example.com:443?type=quic&security=tls&sni=cdn.example.com',
            dns: SumiDns.cloudflare,
          ),
        ];

        for (final item in cases) {
          final server = VlessUriParser.parse(item.link);
          final config = SingBoxConfigBuilder.build(
            server: server,
            dns: item.dns,
          );
          debugPrint('Sumi native test: validating ${item.label}');
          await client.checkConfig(config).timeout(const Duration(seconds: 45));
        }

        debugPrint('Sumi native test: all configurations accepted');
      } finally {
        await client.dispose().timeout(const Duration(seconds: 15));
      }
    },
  );
}
