import 'dart:convert';

import '../models/sumi_server.dart';

class SingBoxConfigBuilder {
  static String build({
    required SumiServer server,
    required SumiDns dns,
  }) {
    final outbound = <String, dynamic>{
      'type': 'vless',
      'tag': 'proxy',
      'server': server.host,
      'server_port': server.port,
      'uuid': server.uuid,
      'domain_resolver': 'dns-local',
    };

    final flow = server.parameter('flow');
    if (flow.isNotEmpty) outbound['flow'] = flow;

    if (server.parameters.containsKey('packet_encoding')) {
      outbound['packet_encoding'] = server.parameter('packet_encoding');
    }

    final security = server.parameter('security', 'none').toLowerCase();
    if (security == 'tls' || security == 'reality') {
      final sni = server.parameter(
        'sni',
        server.parameter('servername', server.host),
      );
      final tls = <String, dynamic>{
        'enabled': true,
        'server_name': sni,
        'utls': {
          'enabled': true,
          'fingerprint': server.parameter('fp', 'chrome'),
        },
      };

      final alpn = server.parameter('alpn');
      if (alpn.isNotEmpty) {
        tls['alpn'] = alpn
            .split(',')
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty)
            .toList();
      }

      final insecure = server.parameter('allowinsecure').toLowerCase();
      if (insecure == '1' || insecure == 'true') {
        tls['insecure'] = true;
      }

      if (security == 'reality') {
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

    final transport = _buildTransport(server);
    if (transport != null) outbound['transport'] = transport;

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
        throw UnsupportedError('Unsupported VLESS transport: $type');
    }
  }
}
