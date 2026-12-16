class SumiServer {
  const SumiServer({
    required this.id,
    required this.name,
    required this.shareLink,
    required this.host,
    required this.port,
    required this.uuid,
    required this.parameters,
    this.protocol = 'vless',
    this.subscriptionId,
  });

  final String id;
  final String name;
  final String shareLink;
  final String host;
  final int port;
  final String uuid;
  final String protocol;
  final Map<String, String> parameters;
  final String? subscriptionId;

  String parameter(String key, [String fallback = '']) =>
      parameters[key] ?? fallback;

  SumiServer copyWith({
    String? id,
    String? protocol,
    String? subscriptionId,
    bool clearSubscriptionId = false,
  }) {
    return SumiServer(
      id: id ?? this.id,
      name: name,
      shareLink: shareLink,
      host: host,
      port: port,
      uuid: uuid,
      protocol: protocol ?? this.protocol,
      parameters: parameters,
      subscriptionId:
          clearSubscriptionId ? null : subscriptionId ?? this.subscriptionId,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'shareLink': shareLink,
        'host': host,
        'port': port,
        'uuid': uuid,
        'protocol': protocol,
        'parameters': parameters,
        'subscriptionId': subscriptionId,
      };

  factory SumiServer.fromJson(Map<String, dynamic> json) {
    final rawParameters = json['parameters'] as Map? ?? const {};
    return SumiServer(
      id: json['id'] as String,
      name: json['name'] as String,
      shareLink: json['shareLink'] as String,
      host: json['host'] as String,
      port: (json['port'] as num).toInt(),
      uuid: json['uuid'] as String? ?? '',
      protocol: (json['protocol'] as String? ?? 'vless').toLowerCase(),
      parameters: rawParameters.map(
        (key, value) => MapEntry(key.toString(), value.toString()),
      ),
      subscriptionId: json['subscriptionId'] as String?,
    );
  }
}

enum SumiDns { cloudflare, google, adguard }

extension SumiDnsDetails on SumiDns {
  String get label {
    switch (this) {
      case SumiDns.cloudflare:
        return 'Cloudflare (1.1.1.1)';
      case SumiDns.google:
        return 'Google (8.8.8.8)';
      case SumiDns.adguard:
        return 'AdGuard (94.140.14.14)';
    }
  }

  String get serverAddress {
    switch (this) {
      case SumiDns.cloudflare:
        return '1.1.1.1';
      case SumiDns.google:
        return '8.8.8.8';
      case SumiDns.adguard:
        return '94.140.14.14';
    }
  }

  String get tlsServerName {
    switch (this) {
      case SumiDns.cloudflare:
        return 'cloudflare-dns.com';
      case SumiDns.google:
        return 'dns.google';
      case SumiDns.adguard:
        return 'dns.adguard-dns.com';
    }
  }

  static SumiDns fromName(String? value) {
    return SumiDns.values.firstWhere(
      (dns) => dns.name == value,
      orElse: () => SumiDns.cloudflare,
    );
  }
}
