import 'dart:collection';

import 'package:toml/toml.dart';

import '../models/models.dart';
import 'dns_name.dart';
import 'easytier_acl_parser.dart';

/// Converts EasyTier TOML [tomlContent] into an editable [Network].
Network parseEasyTierConfig(String tomlContent) {
  final doc = TomlDocument.parse(tomlContent);
  final config = _TrackingMap(doc.toMap());

  final network = Network();

  network.hostname = _optString(config['hostname'], 'hostname');

  if (_optMap(config['network_identity'], 'network_identity')
      case final identity?) {
    network.networkName =
        _optString(identity['network_name'], 'network_identity.network_name') ??
        network.networkName;
    network.networkSecret = _optString(
      identity['network_secret'],
      'network_identity.network_secret',
    );
  }

  network.netNamespace = _optString(config['netns'], 'netns');
  network.ipv4 = _optString(config['ipv4'], 'ipv4');
  network.ipv6 = _optString(config['ipv6'], 'ipv6');
  network.ipv6PublicAddressProvider =
      _optBool(
        config['ipv6_public_addr_provider'],
        'ipv6_public_addr_provider',
      ) ??
      network.ipv6PublicAddressProvider;
  network.ipv6PublicAddressAuto =
      _optBool(config['ipv6_public_addr_auto'], 'ipv6_public_addr_auto') ??
      network.ipv6PublicAddressAuto;
  network.ipv6PublicAddressPrefix = _optString(
    config['ipv6_public_addr_prefix'],
    'ipv6_public_addr_prefix',
  );

  final dhcp = config['dhcp'];
  if (dhcp is bool) {
    network.dhcp = dhcp;
  } else if (dhcp is String) {
    if (dhcp.trim().isEmpty) {
      throw const FormatException('dhcp CIDR cannot be empty');
    }
    network.dhcp = true;
    network.dhcpIpv4Cidr = dhcp;
  } else if (dhcp != null) {
    throw const FormatException('dhcp must be a boolean or CIDR string');
  }

  final dhcpv6 = config['dhcpv6'];
  if (dhcpv6 is bool) {
    network.dhcpv6 = dhcpv6;
  } else if (dhcpv6 is String) {
    if (dhcpv6.trim().isEmpty) {
      throw const FormatException('dhcpv6 CIDR cannot be empty');
    }
    network.dhcpv6 = true;
    network.dhcpIpv6Cidr = dhcpv6;
  } else if (dhcpv6 != null) {
    throw const FormatException('dhcpv6 must be a boolean or CIDR string');
  }

  if (_optMap(config['dns'], 'dns') case final rawDns?) {
    network.dns = _parseDns(rawDns);
  }

  if (_optList(config['listeners'], 'listeners') case final listeners?) {
    network.listeners = _stringList(listeners, 'listeners');
  }

  if (_optList(config['mapped_listeners'], 'mapped_listeners')
      case final mappedListeners?) {
    network.mappedListeners = [
      for (final item in _stringList(mappedListeners, 'mapped_listeners'))
        Uri.parse(item),
    ];
  }

  if (_optList(config['exit_nodes'], 'exit_nodes') case final exitNodes?) {
    network.exitNodes = _stringList(exitNodes, 'exit_nodes');
  }

  if (_optList(config['peer'], 'peer') case final peers?) {
    network.nodes = _parsePeers(peers);
  }

  if (_optList(config['proxy_network'], 'proxy_network')
      case final proxies?) {
    network.proxyNetworks = [
      for (final item in proxies)
        _parseProxyNetwork(_reqMap(item, 'proxy_network[]')),
    ];
  }

  if (_optList(config['routes'], 'routes') case final routes?) {
    network.routes = _stringList(routes, 'routes');
  }

  if (_optString(config['socks5_proxy'], 'socks5_proxy') case final proxy?) {
    network.socks5Proxy = Uri.parse(proxy);
  }

  if (_optList(config['port_forward'], 'port_forward') case final forwards?) {
    network.portForwards = [
      for (final item in forwards)
        _parsePortForward(_reqMap(item, 'port_forward[]')),
    ];
  }

  if (_optMap(config['vpn_portal_config'], 'vpn_portal_config')
      case final portal?) {
    network.vpnPortal = _parseVpnPortal(portal);
  }

  if (_optMap(config['secure_mode'], 'secure_mode') case final secureMode?) {
    network.secureMode = _parseSecureMode(secureMode);
  }

  if (_optMap(config['acl'], 'acl') case final acl?) {
    network.acl = parseEasyTierAcl(acl);
  }

  if (_optList(config['tcp_whitelist'], 'tcp_whitelist')
      case final whitelist?) {
    network.tcpWhitelist = _stringList(whitelist, 'tcp_whitelist');
  }

  if (_optList(config['udp_whitelist'], 'udp_whitelist')
      case final whitelist?) {
    network.udpWhitelist = _stringList(whitelist, 'udp_whitelist');
  }

  if (_optList(config['stun_servers'], 'stun_servers') case final servers?) {
    network.stunServers = _stringList(servers, 'stun_servers');
  }

  if (_optList(config['tcp_stun_servers'], 'tcp_stun_servers')
      case final servers?) {
    network.tcpStunServers = _stringList(servers, 'tcp_stun_servers');
  }

  if (_optList(config['stun_servers_v6'], 'stun_servers_v6')
      case final servers?) {
    network.stunServersV6 = _stringList(servers, 'stun_servers_v6');
  }

  network.credentialFile = _optString(
    config['credential_file'],
    'credential_file',
  );

  if (_optList(config['managed_credentials'], 'managed_credentials')
      case final credentials?) {
    network.managedCredentials = [
      for (final item in credentials)
        _parseManagedCredential(_reqMap(item, 'managed_credentials[]')),
    ];
  }

  if (_optMap(config['flags'], 'flags') case final rawFlags?) {
    final flags = _TrackingMap(rawFlags);
    network.flags = _parseFlags(flags);
    network.additionalFlags = flags.unread;
  }

  if (network.dns?.domain case final String domain when domain.isNotEmpty) {
    network.flags.dnsZone = domain;
  }

  network.additionalConfiguration = config.unread;

  return network;
}

/// Tracks which fields the typed parser consumed, so the unread ones become
/// extensions without a second copy of the schema.
final class _TrackingMap extends MapBase<dynamic, dynamic> {
  _TrackingMap(Map<dynamic, dynamic> source) : _source = source;

  final Map<dynamic, dynamic> _source;
  final _read = <Object?>{};

  Map<String, Object?> get unread => {
    for (final MapEntry(:key, :value) in _source.entries)
      if (!_read.contains(key)) key as String: value as Object?,
  };

  @override
  Iterable<dynamic> get keys => _source.keys;

  @override
  dynamic operator [](Object? key) {
    _read.add(key);
    return _source[key];
  }

  @override
  void operator []=(dynamic key, dynamic value) => _source[key] = value;

  @override
  void clear() => _source.clear();

  @override
  dynamic remove(Object? key) => _source.remove(key);
}

Map<dynamic, dynamic> _reqMap(Object? value, String field) => value is Map
    ? value
    : throw FormatException('$field must be a table');

Map<dynamic, dynamic>? _optMap(Object? value, String field) =>
    value == null ? null : _reqMap(value, field);

List<dynamic>? _optList(Object? value, String field) => value == null
    ? null
    : (value is List ? value : throw FormatException('$field must be a list'));

String? _optString(Object? value, String field) => value == null
    ? null
    : (value is String
          ? value
          : throw FormatException('$field must be a string'));

String _reqString(Object? value, String field) => value is String
    ? value
    : throw FormatException('$field must be a string');

bool? _optBool(Object? value, String field) => value == null
    ? null
    : (value is bool
          ? value
          : throw FormatException('$field must be a boolean'));

int? _optInt(Object? value, String field) => value == null
    ? null
    : (value is int ? value : throw FormatException('$field must be an integer'));

int _reqInt(Object? value, String field) => value is int
    ? value
    : throw FormatException('$field must be an integer');

List<Node> _parsePeers(List<dynamic> peers) => [
  for (final raw in peers)
    () {
      final peer = _reqMap(raw, 'peer[]');
      final uri = _reqString(peer['uri'], 'peer[].uri');
      final url = Uri.tryParse(uri);
      if (url == null || !isValidNodeUrl(uri, url)) {
        throw FormatException('Invalid peer URI: $uri');
      }
      return Node(
        name: uri,
        url: url,
        publicKey: _optString(
          peer['peer_public_key'],
          'peer[].peer_public_key',
        ),
      );
    }(),
];

NodeProtocol? _parseNodeProtocol(String scheme) =>
    switch (scheme.toLowerCase()) {
      'tcp' => NodeProtocol.tcp,
      'udp' => NodeProtocol.udp,
      'ws' => NodeProtocol.ws,
      'wss' => NodeProtocol.wss,
      'quic' => NodeProtocol.quic,
      'wg' => NodeProtocol.wg,
      _ => null,
    };

List<String> _stringList(Object? value, [String field = 'list']) {
  if (value == null) return [];
  final list = _optList(value, field)!;
  return [for (final item in list) _reqString(item, '$field[]')];
}

ProxyNetwork _parseProxyNetwork(Map<dynamic, dynamic> data) => ProxyNetwork(
  cidr: _reqString(data['cidr'], 'proxy_network.cidr'),
  mappedCidr: _optString(data['mapped_cidr'], 'proxy_network.mapped_cidr'),
  allow: _stringList(data['allow'], 'proxy_network.allow'),
);

PortForward _parsePortForward(Map<dynamic, dynamic> data) => PortForward(
  protocol: _reqString(data['proto'], 'port_forward.proto'),
  bindAddress: _reqString(data['bind_addr'], 'port_forward.bind_addr'),
  destinationAddress: _reqString(data['dst_addr'], 'port_forward.dst_addr'),
  comment: _optString(data['comment'], 'port_forward.comment'),
);

VpnPortal _parseVpnPortal(Map<dynamic, dynamic> data) => VpnPortal(
  enabled: _optBool(data['enabled'], 'vpn_portal_config.enabled') ?? true,
  wireguardListen: _reqString(
    data['wireguard_listen'],
    'vpn_portal_config.wireguard_listen',
  ),
  wireguardPrivateKey: _optString(
    data['wireguard_private_key'],
    'vpn_portal_config.wireguard_private_key',
  ),
  clients:
      switch (_optList(data['clients'], 'vpn_portal_config.clients')) {
        null => [],
        final clients => [
          for (final item in clients)
            _parseVpnPortalClient(
              _reqMap(item, 'vpn_portal_config.clients[]'),
            ),
        ],
      },
);

VpnPortalClient _parseVpnPortalClient(Map<dynamic, dynamic> data) =>
    VpnPortalClient(
      name: _reqString(data['name'], 'vpn_portal_config.clients[].name'),
      virtualIp: _reqString(
        data['virtual_ip'],
        'vpn_portal_config.clients[].virtual_ip',
      ),
      groups: _stringList(
        data['groups'],
        'vpn_portal_config.clients[].groups',
      ),
    );

SecureMode _parseSecureMode(Map<dynamic, dynamic> data) => SecureMode(
  enabled: _optBool(data['enabled'], 'secure_mode.enabled') ?? true,
  localPrivateKey: _optString(
    data['local_private_key'],
    'secure_mode.local_private_key',
  ),
  localPublicKey: _optString(
    data['local_public_key'],
    'secure_mode.local_public_key',
  ),
);

ManagedCredential _parseManagedCredential(Map<dynamic, dynamic> data) =>
    ManagedCredential(
      id: _reqString(
        data['credential_id'],
        'managed_credentials.credential_id',
      ),
      secret: _reqString(
        data['credential_secret'],
        'managed_credentials.credential_secret',
      ),
      expiryUnix: _reqInt(
        data['expiry_unix'],
        'managed_credentials.expiry_unix',
      ),
      groups: _stringList(data['groups'], 'managed_credentials.groups'),
      allowRelay:
          _optBool(data['allow_relay'], 'managed_credentials.allow_relay') ??
          false,
      allowedProxyCidrs: _stringList(
        data['allowed_proxy_cidrs'],
        'managed_credentials.allowed_proxy_cidrs',
      ),
      reusable:
          _optBool(data['reusable'], 'managed_credentials.reusable') ?? true,
    );

DnsConfig _parseDns(Map<dynamic, dynamic> source) {
  final data = _TrackingMap(source);
  final rawDomain = data['domain'];
  if (rawDomain != null && rawDomain is! String) {
    throw const FormatException('dns.domain must be a string');
  }
  final domain = rawDomain is String && rawDomain.trim().isNotEmpty
      ? rawDomain.trim()
      : null;
  final rawZones = data['zone'];
  final zones = <DnsZone>[];
  if (rawZones != null && rawZones is! List) {
    throw const FormatException('dns.zone must be an array of tables');
  }
  if (rawZones is List) {
    for (final entry in rawZones) {
      if (entry is! Map) {
        throw const FormatException('DNS zone entry must be a map');
      }
      final zone = _TrackingMap(entry);
      final origin = zone['origin']?.toString().trim() ?? '';
      if (origin.isEmpty) {
        throw const FormatException('DNS zone origin cannot be empty');
      }
      final ttl = _parseDnsTtl(zone['ttl']);
      final records = <DnsRecord>[];
      final rawRecords = zone['records'];
      if (rawRecords != null && rawRecords is! List) {
        throw const FormatException('DNS records must be an array');
      }
      if (rawRecords is List) {
        for (final rawRecord in rawRecords) {
          if (rawRecord is! Map) {
            throw const FormatException('DNS record entry must be a map');
          }
          final record = _TrackingMap(rawRecord);
          final name = record['name']?.toString().trim() ?? '';
          final value = record['value']?.toString() ?? '';
          final typeText = record['type']?.toString() ?? '';
          final type = DnsRecordType.tryParse(typeText);
          if (name.isEmpty || value.trim().isEmpty || type == null) {
            throw FormatException('Invalid DNS record: $rawRecord');
          }
          records.add(
            DnsRecord(
              name: name,
              type: type,
              value: value,
              ttl: _parseDnsTtl(record['ttl']),
            ),
          );
          if (record.unread.isNotEmpty) {
            throw FormatException(
              'Unknown DNS record keys: ${record.unread.keys.join(', ')}',
            );
          }
        }
      }
      if (zone.unread.isNotEmpty) {
        throw FormatException(
          'Unknown DNS zone keys: ${zone.unread.keys.join(', ')}',
        );
      }
      zones.add(DnsZone(origin: origin, ttl: ttl, records: records));
    }
  }
  if (data.unread.isNotEmpty) {
    throw FormatException('Unknown DNS keys: ${data.unread.keys.join(', ')}');
  }
  return DnsConfig(domain: domain, zones: zones);
}

int? _parseDnsTtl(Object? value) {
  if (value == null) return null;
  if (value is! int || value < 0 || value > 2147483647) {
    throw const FormatException(
      'DNS TTL must be an integer from 0 to 2147483647',
    );
  }
  return value;
}

NetworkFlags _parseFlags(_TrackingMap data) {
  CompressionAlgorithm parseCompressionAlgorithm(String value) =>
      switch (value.toLowerCase()) {
        'zstd' => CompressionAlgorithm.zstd,
        'lzo' => CompressionAlgorithm.lzo,
        _ => CompressionAlgorithm.none,
      };

  EncryptionAlgorithm parseEncryptionAlgorithm(Object? value) {
    if (value == null) return NetworkFlags().encryptionAlgorithm;
    if (value is! String) {
      throw const FormatException('encryption_algorithm must be a string');
    }
    return switch (value.toLowerCase()) {
      'aes-gcm' || 'openssl-aes-gcm' => EncryptionAlgorithm.aesGcm,
      'aes-256-gcm' || 'openssl-aes-256-gcm' => EncryptionAlgorithm.aes256Gcm,
      'chacha20' ||
      'chacha20-poly1305' ||
      'openssl-chacha20' => EncryptionAlgorithm.chacha20,
      'xor' => EncryptionAlgorithm.xor,
      _ => throw FormatException('Unsupported encryption_algorithm', value),
    };
  }

  int? parseOptionalInt(Object? value, String field) => switch (value) {
    null => null,
    int number => number,
    String text => int.tryParse(text) ??
        (throw FormatException('$field must be an integer')),
    _ => throw FormatException('$field must be an integer'),
  };

  return NetworkFlags(
    defaultProtocol: switch (_optString(
      data['default_protocol'],
      'flags.default_protocol',
    )) {
      String protocol => _parseNodeProtocol(protocol) ?? NodeProtocol.tcp,
      null => NodeProtocol.tcp,
    },
    deviceName: _optString(data['dev_name'], 'flags.dev_name') ?? '',
    enableEncryption:
        _optBool(data['enable_encryption'], 'flags.enable_encryption') ?? true,
    enableIpv6: _optBool(data['enable_ipv6'], 'flags.enable_ipv6') ?? true,
    mtu: _optInt(data['mtu'], 'flags.mtu') ?? 1380,
    latencyFirst:
        _optBool(data['latency_first'], 'flags.latency_first') ?? false,
    enableExitNode:
        _optBool(data['enable_exit_node'], 'flags.enable_exit_node') ?? false,
    proxyForwardBySystem:
        _optBool(
          data['proxy_forward_by_system'],
          'flags.proxy_forward_by_system',
        ) ??
        false,
    noTun: _optBool(data['no_tun'], 'flags.no_tun') ?? false,
    useSmoltcp: _optBool(data['use_smoltcp'], 'flags.use_smoltcp') ?? false,
    relayNetworkWhitelist:
        _optString(
          data['relay_network_whitelist'],
          'flags.relay_network_whitelist',
        ) ??
        '*',
    disableP2p: _optBool(data['disable_p2p'], 'flags.disable_p2p') ?? false,
    p2pOnly: _optBool(data['p2p_only'], 'flags.p2p_only') ?? false,
    lazyP2p: _optBool(data['lazy_p2p'], 'flags.lazy_p2p') ?? false,
    relayAllPeerRpc:
        _optBool(data['relay_all_peer_rpc'], 'flags.relay_all_peer_rpc') ??
        false,
    disableTcpHolePunching:
        _optBool(
          data['disable_tcp_hole_punching'],
          'flags.disable_tcp_hole_punching',
        ) ??
        false,
    disableUdpHolePunching:
        _optBool(
          data['disable_udp_hole_punching'],
          'flags.disable_udp_hole_punching',
        ) ??
        false,
    multiThread: _optBool(data['multi_thread'], 'flags.multi_thread') ?? true,
    compressionAlgorithm: switch (_optString(
      data['data_compress_algo'],
      'flags.data_compress_algo',
    )) {
      String algorithm => parseCompressionAlgorithm(algorithm),
      null => CompressionAlgorithm.none,
    },
    bindDevice: _optBool(data['bind_device'], 'flags.bind_device') ?? true,
    enableKcpProxy:
        _optBool(data['enable_kcp_proxy'], 'flags.enable_kcp_proxy') ?? false,
    disableKcpInput:
        _optBool(data['disable_kcp_input'], 'flags.disable_kcp_input') ?? false,
    disableRelayKcp:
        _optBool(data['disable_relay_kcp'], 'flags.disable_relay_kcp') ?? false,
    enableRelayForeignNetworkKcp:
        _optBool(
          data['enable_relay_foreign_network_kcp'],
          'flags.enable_relay_foreign_network_kcp',
        ) ??
        false,
    acceptDns: _optBool(data['accept_dns'], 'flags.accept_dns') ?? false,
    privateMode: _optBool(data['private_mode'], 'flags.private_mode') ?? false,
    enableQuicProxy:
        _optBool(data['enable_quic_proxy'], 'flags.enable_quic_proxy') ?? false,
    disableQuicInput:
        _optBool(data['disable_quic_input'], 'flags.disable_quic_input') ??
        false,
    disableRelayQuic:
        _optBool(data['disable_relay_quic'], 'flags.disable_relay_quic') ??
        false,
    enableRelayForeignNetworkQuic:
        _optBool(
          data['enable_relay_foreign_network_quic'],
          'flags.enable_relay_foreign_network_quic',
        ) ??
        false,
    foreignRelayBpsLimit: parseOptionalInt(
      data['foreign_relay_bps_limit'],
      'flags.foreign_relay_bps_limit',
    ),
    multiThreadCount:
        _optInt(data['multi_thread_count'], 'flags.multi_thread_count') ?? 2,
    encryptionAlgorithm: parseEncryptionAlgorithm(data['encryption_algorithm']),
    disableSymmetricHolePunching:
        _optBool(
          data['disable_sym_hole_punching'],
          'flags.disable_sym_hole_punching',
        ) ??
        false,
    dnsZone:
        _optString(data['tld_dns_zone'], 'flags.tld_dns_zone') ??
        defaultDnsDomain,
    quicListenPort: _optInt(
      data['quic_listen_port'],
      'flags.quic_listen_port',
    ),
    needP2p: _optBool(data['need_p2p'], 'flags.need_p2p') ?? false,
    instanceReceiveBpsLimit: parseOptionalInt(
      data['instance_recv_bps_limit'],
      'flags.instance_recv_bps_limit',
    ),
    disableUpnp: _optBool(data['disable_upnp'], 'flags.disable_upnp') ?? false,
    disableRelayData:
        _optBool(data['disable_relay_data'], 'flags.disable_relay_data') ??
        false,
    preferPeerRelay:
        _optBool(data['prefer_peer_relay'], 'flags.prefer_peer_relay') ?? false,
    enableUdpBroadcastRelay:
        _optBool(
          data['enable_udp_broadcast_relay'],
          'flags.enable_udp_broadcast_relay',
        ) ??
        false,
    socketMark: _optInt(data['socket_mark'], 'flags.socket_mark'),
    enableUdpFec:
        _optBool(data['enable_udp_fec'], 'flags.enable_udp_fec') ?? false,
    enableUdpFecKcp:
        _optBool(data['enable_udp_fec_kcp'], 'flags.enable_udp_fec_kcp') ??
        false,
    enableUdpFecQuic:
        _optBool(data['enable_udp_fec_quic'], 'flags.enable_udp_fec_quic') ??
        false,
  );
}
