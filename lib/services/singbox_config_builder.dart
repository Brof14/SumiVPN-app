import 'dart:convert';

import '../models/sumi_server.dart';

class SingBoxConfigBuilder {
  static String build({
    required SumiServer server,
    required SumiDns dns,
  }) {
    final protocol = server.protocol.toLowerCase();
    final outbound = <String, dynamic>{
      'type': protocol,
      'tag': 'proxy',
      'server': server.host,
      'server_port': server.port,
      'domain_resolver': 'dns-local',
    };

    switch (protocol) {
      case 'vless':
        outbound['uuid'] = server.uuid;
        final flow = server.parameter('flow');
        if (flow.isNotEmpty) outbound['flow'] = flow;
        if (server.parameters.containsKey('packet_encoding')) {
          outbound['packet_encoding'] = server.parameter('packet_encoding');
        }
        break;
      case 'vmess':
        outbound['uuid'] = server.uuid;
        outbound['security'] = server.parameter('encryption', 'auto');
        final alterId = int.tryParse(server.parameter('alter_id', '0')) ?? 0;
        outbound['alter_id'] = alterId;
        if (server.parameters.containsKey('packet_encoding')) {
          outbound['packet_encoding'] = server.parameter('packet_encoding');
        }
        break;
      case 'trojan':
        outbound['password'] = server.parameter('password');
        break;
      case 'shadowsocks':
        outbound['method'] = server.parameter('method');
        outbound['password'] = server.parameter('password');
        final plugin = server.parameter('plugin_name');
        if (plugin.isNotEmpty) {
          outbound['plugin'] = plugin;
          final pluginOptions = server.parameter('plugin_opts');
          if (pluginOptions.isNotEmpty) {
            outbound['plugin_opts'] = pluginOptions;
          }
        }
        break;
      case 'hysteria2':
        outbound['password'] = server.parameter('password');
        final obfsType = server.parameter('obfs');
        final obfsPassword = server.parameter('obfs-password');
        if (obfsType.isNotEmpty) {
          outbound['obfs'] = {
            'type': obfsType,
            if (obfsPassword.isNotEmpty) 'password': obfsPassword,
          };
        }
        _putPositiveInt(outbound, 'up_mbps', server.parameter('up'));
        _putPositiveInt(outbound, 'down_mbps', server.parameter('down'));
        final ports = server.parameter('mport');
        if (ports.isNotEmpty) {
          outbound['server_ports'] =
              ports.split(',').map((item) => item.trim()).where((item) => item.isNotEmpty).toList();
        }
        final hopInterval = server.parameter('hop_interval');
        if (hopInterval.isNotEmpty) outbound['hop_interval'] = hopInterval;
        break;
      case 'tuic':
        outbound['uuid'] = server.uuid;
        outbound['password'] = server.parameter('password');
        outbound['congestion_control'] =
            server.parameter('congestion_control', 'bbr');
        outbound['udp_relay_mode'] = server.parameter('udp_relay_mode', 'native');
        if (_isTrue(server.parameter('zero_rtt_handshake'))) {
          outbound['zero_rtt_handshake'] = true;
        }
        final heartbeat = server.parameter('heartbeat');
        if (heartbeat.isNotEmpty) outbound['heartbeat'] = heartbeat;
        break;
      case 'http':
        final username = server.parameter('username');
        final password = server.parameter('password');
        if (username.isNotEmpty) outbound['username'] = username;
        if (password.isNotEmpty) outbound['password'] = password;
        break;
      case 'socks':
        outbound['version'] = server.parameter('version', '5');
        final username = server.parameter('username');
        final password = server.parameter('password');
        if (username.isNotEmpty) outbound['username'] = username;
        if (password.isNotEmpty) outbound['password'] = password;
        break;
      default:
        throw UnsupportedError('Unsupported sing-box outbound protocol: $protocol');
    }

    final security = server.parameter(
      'security',
      const {'trojan', 'hysteria2', 'tuic'}.contains(protocol) ? 'tls' : 'none',
    ).toLowerCase();
    final needsTls = security == 'tls' ||
        security == 'reality' ||
        const {'trojan', 'hysteria2', 'tuic'}.contains(protocol);
    if (needsTls) {
      final sni = server.parameter(
        'sni',
        server.parameter(
          'servername',
          server.parameter('server_name', server.host),
        ),
      );
      final tls = <String, dynamic>{
        'enabled': true,
        'server_name': sni,
      };

      final fingerprint = server.parameter(
        'fp',
        protocol == 'vless' ? 'chrome' : '',
      );
      if (fingerprint.isNotEmpty) {
        tls['utls'] = {
          'enabled': true,
          'fingerprint': fingerprint,
        };
      }

      final alpn = server.parameter('alpn');
      if (alpn.isNotEmpty) {
        tls['alpn'] = alpn
            .split(',')
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty)
            .toList();
      }

      if (_isTrue(server.parameter('allowinsecure'))) {
        tls['insecure'] = true;
      }

      if (security == 'reality' && protocol == 'vless') {
        tls['reality'] = {
          'enabled': true,
          'public_key': server.parameter(
            'pbk',
            server.parameter('publickey'),
          ),
          'short_id': server.parameter(
            'sid',
            server.parameter('shortid'),
          ),
        };
      }
      outbound['tls'] = tls;
    }

    if (const {'vless', 'vmess', 'trojan'}.contains(protocol)) {
      final transport = _buildTransport(server);
      if (transport != null) outbound['transport'] = transport;
    }

    final config = <String, dynamic>{
      'log': {
        'level': 'warn',
        'timestamp': true,
      },
      'dns': {
        'servers': [
          {
            'type': 'local',
            'tag': 'dns-local',
          },
          {
            'type': 'https',
            'tag': 'dns-remote',
            'server': dns.serverAddress,
            'server_port': 443,
            'path': '/dns-query',
            'tls': {
              'enabled': true,
              'server_name': dns.tlsServerName,
            },
            'detour': 'proxy',
          },
        ],
        'final': 'dns-remote',
        'strategy': 'prefer_ipv4',
      },
      'inbounds': [
        {
          'type': 'tun',
          'tag': 'tun-in',
          'address': [
            '172.19.0.1/30',
            'fdfe:dcba:9876::1/126',
          ],
          'mtu': 1500,
          'auto_route': true,
          'strict_route': true,
        },
      ],
      'outbounds': [
        outbound,
        {
          'type': 'direct',
          'tag': 'direct',
        },
        {
          'type': 'block',
          'tag': 'block',
        },
      ],
      'route': {
        'auto_detect_interface': true,
        'rules': [
          {
            'protocol': 'dns',
            'action': 'hijack-dns',
          },
        ],
        'final': 'proxy',
      },
    };

    return const JsonEncoder.withIndent('  ').convert(config);
  }

  static void _putPositiveInt(
    Map<String, dynamic> target,
    String key,
    String source,
  ) {
    final value = int.tryParse(source);
    if (value != null && value > 0) target[key] = value;
  }

  static bool _isTrue(String value) =>
      const {'1', 'true', 'yes'}.contains(value.toLowerCase());

  static Map<String, dynamic>? _buildTransport(SumiServer server) {
    final type = server.parameter('type', 'tcp').toLowerCase();
    final path = server.parameter('path');
    final host = server.parameter('host');

    switch (type) {
      case 'tcp':
        return null;
      case 'ws':
        final headers = <String, String>{};
        if (host.isNotEmpty) headers['Host'] = host;
        final earlyData = int.tryParse(server.parameter('ed')) ?? 0;
        return {
          'type': 'ws',
          if (path.isNotEmpty) 'path': path,
          if (headers.isNotEmpty) 'headers': headers,
          if (earlyData > 0) 'max_early_data': earlyData,
          if (server.parameter('eh').isNotEmpty)
            'early_data_header_name': server.parameter('eh'),
        };
      case 'grpc':
        return {
          'type': 'grpc',
          if (server.parameter('servicename').isNotEmpty)
            'service_name': server.parameter('servicename')
          else if (server.parameter('service_name').isNotEmpty)
            'service_name': server.parameter('service_name'),
        };
      case 'http':
      case 'h2':
        return {
          'type': 'http',
          if (host.isNotEmpty) 'host': [host],
          if (path.isNotEmpty) 'path': path,
        };
      case 'httpupgrade':
        return {
          'type': 'httpupgrade',
          if (host.isNotEmpty) 'host': host,
          if (path.isNotEmpty) 'path': path,
        };
      case 'quic':
        return {'type': 'quic'};
      default:
        throw UnsupportedError('Unsupported V2Ray transport: $type');
    }
  }
}
