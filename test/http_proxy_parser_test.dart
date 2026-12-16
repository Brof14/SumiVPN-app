import 'package:flutter_test/flutter_test.dart';
import 'package:sumi_vpn/services/vless_uri_parser.dart';

void main() {
  test('uses the standard port for HTTP and HTTPS proxies', () {
    final httpsProxy = VlessUriParser.parse(
      'https://user:password@https-proxy.example.com:443',
    );
    final httpProxy = VlessUriParser.parse(
      'http://user:password@http-proxy.example.com:80',
    );

    expect(httpsProxy.protocol, 'http');
    expect(httpsProxy.port, 443);
    expect(httpsProxy.parameter('security'), 'tls');
    expect(httpsProxy.parameter('username'), 'user');
    expect(httpProxy.protocol, 'http');
    expect(httpProxy.port, 80);
    expect(httpProxy.parameter('security'), 'none');
  });

  test('keeps non-default HTTP proxy ports', () {
    final proxy = VlessUriParser.parse(
      'https://user:password@proxy.example.com:2096',
    );

    expect(proxy.port, 2096);
  });
}
