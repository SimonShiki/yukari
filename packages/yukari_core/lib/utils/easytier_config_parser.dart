import 'dart:io';

import 'package:toml/toml.dart';

import '../models/models.dart';
import 'dns_name.dart';
import 'easytier_acl_parser.dart';
import 'toml_table_reader.dart';

/// Converts EasyTier TOML [tomlContent] into an editable [Network].
Network parseEasyTierConfig(String tomlContent) {
  final doc = TomlDocument.parse(tomlContent);
  final config = TomlTrackingMap(doc.toMap());

  final network = Network();

  network.hostname = optString(config['hostname'], 'hostname');

  if (optMap(config['network_identity'], 'network_identity')
      case final identity?) {
    network.networkName =
        optString(identity['network_name'], 'network_identity.network_name') ??
        network.networkName;
    network.networkSecret = optString(
      identity['network_secret'],
      'network_identity.network_secret',
    );
  }

  network.netNamespace = optString(config['netns'], 'netns');
  network.ipv4 = _normalizeIpv4(optString(config['ipv4'], 'ipv4'));
  network.ipv6 = optString(config['ipv6'], 'ipv6');
  network.ipv6PublicAddressProvider =
      optBool(
        config['ipv6_public_addr_provider'],
        'ipv6_public_addr_provider',
      ) ??
      network.ipv6PublicAddressProvider;
  network.ipv6PublicAddressAuto =
      optBool(config['ipv6_public_addr_auto'], 'ipv6_public_addr_auto') ??
      network.ipv6PublicAddressAuto;
  network.ipv6PublicAddressPrefix = optString(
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

  if (optMap(config['dns'], 'dns') case final rawDns?) {
    network.dns = _parseDns(rawDns);
  }

  if (optList(config['listeners'], 'listeners') case final listeners?) {
    network.listeners = optStringList(listeners, 'listeners');
  }

  if (optList(config['mapped_listeners'], 'mapped_listeners')
      case final mappedListeners?) {
    network.mappedListeners = [
      for (final item in optStringList(mappedListeners, 'mapped_listeners'))
        Uri.parse(item),
    ];
  }

  if (optList(config['exit_nodes'], 'exit_nodes') case final exitNodes?) {
    network.exitNodes = optStringList(exitNodes, 'exit_nodes');
  }

  if (optList(config['peer'], 'peer') case final peers?) {
    network.nodes = _parsePeers(peers);
  }

  if (optList(config['proxy_network'], 'proxy_network') case final proxies?) {
    network.proxyNetworks = [
      for (final item in proxies)
        _parseProxyNetwork(reqMap(item, 'proxy_network[]')),
    ];
  }

  if (optList(config['routes'], 'routes') case final routes?) {
    network.routes = optStringList(routes, 'routes');
  }

  if (optString(config['socks5_proxy'], 'socks5_proxy') case final proxy?) {
    network.socks5Proxy = Uri.parse(proxy);
  }

  if (optList(config['port_forward'], 'port_forward') case final forwards?) {
    network.portForwards = [
      for (final item in forwards)
        _parsePortForward(reqMap(item, 'port_forward[]')),
    ];
  }

  if (optMap(config['vpn_portal_config'], 'vpn_portal_config')
      case final portal?) {
    network.vpnPortal = _parseVpnPortal(portal);
  }

  if (optMap(config['secure_mode'], 'secure_mode') case final secureMode?) {
    network.secureMode = _parseSecureMode(secureMode);
  }

  if (optMap(config['acl'], 'acl') case final acl?) {
    network.acl = parseEasyTierAcl(acl);
  }

  if (optList(config['tcp_whitelist'], 'tcp_whitelist')
      case final whitelist?) {
    network.tcpWhitelist = optStringList(whitelist, 'tcp_whitelist');
  }

  if (optList(config['udp_whitelist'], 'udp_whitelist')
      case final whitelist?) {
    network.udpWhitelist = optStringList(whitelist, 'udp_whitelist');
  }

  if (optList(config['stun_servers'], 'stun_servers') case final servers?) {
    network.stunServers = optStringList(servers, 'stun_servers');
  }

  if (optList(config['tcp_stun_servers'], 'tcp_stun_servers')
      case final servers?) {
    network.tcpStunServers = optStringList(servers, 'tcp_stun_servers');
  }

  if (optList(config['stun_servers_v6'], 'stun_servers_v6')
      case final servers?) {
    network.stunServersV6 = optStringList(servers, 'stun_servers_v6');
  }

  network.credentialFile = optString(
    config['credential_file'],
    'credential_file',
  );

  if (optList(config['managed_credentials'], 'managed_credentials')
      case final credentials?) {
    network.managedCredentials = [
      for (final item in credentials)
        _parseManagedCredential(reqMap(item, 'managed_credentials[]')),
    ];
  }

  if (optMap(config['flags'], 'flags') case final rawFlags?) {
    final flags = TomlTrackingMap(rawFlags);
    network.flags = _parseFlags(flags);
    if (flags.unread.isNotEmpty) {
      throw FormatException('Unknown flags: ${flags.unread.keys.join(', ')}');
    }
  }

  if (network.dns?.domain case final String domain when domain.isNotEmpty) {
    network.flags.dnsZone = domain;
  }

  network.additionalConfiguration = config.unread;

  return network;
}

String? _normalizeIpv4(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.contains('/')) return raw;
  return InternetAddress.tryParse(trimmed)?.type == InternetAddressType.IPv4
      ? '$trimmed/24'
      : raw;
}

List<Node> _parsePeers(List<dynamic> peers) => [
  for (final raw in peers)
    () {
      final peer = reqMap(raw, 'peer[]');
      final uri = reqString(peer['uri'], 'peer[].uri');
      final url = Uri.tryParse(uri);
      if (url == null || !isValidNodeUrl(uri, url)) {
        throw FormatException('Invalid peer URI: $uri');
      }
      return Node(
        name: uri,
        url: url,
        publicKey: optString(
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

ProxyNetwork _parseProxyNetwork(Map<dynamic, dynamic> data) => ProxyNetwork(
  cidr: reqString(data['cidr'], 'proxy_network.cidr'),
  mappedCidr: optString(data['mapped_cidr'], 'proxy_network.mapped_cidr'),
  allow: optStringList(data['allow'], 'proxy_network.allow'),
);

PortForward _parsePortForward(Map<dynamic, dynamic> data) => PortForward(
  protocol: reqString(data['proto'], 'port_forward.proto'),
  bindAddress: reqString(data['bind_addr'], 'port_forward.bind_addr'),
  destinationAddress: reqString(data['dst_addr'], 'port_forward.dst_addr'),
  comment: optString(data['comment'], 'port_forward.comment'),
);

VpnPortal _parseVpnPortal(Map<dynamic, dynamic> data) => VpnPortal(
  enabled: optBool(data['enabled'], 'vpn_portal_config.enabled') ?? true,
  wireguardListen: reqString(
    data['wireguard_listen'],
    'vpn_portal_config.wireguard_listen',
  ),
  wireguardPrivateKey: optString(
    data['wireguard_private_key'],
    'vpn_portal_config.wireguard_private_key',
  ),
  clients: switch (optList(data['clients'], 'vpn_portal_config.clients')) {
    null => [],
    final clients => [
      for (final item in clients)
        _parseVpnPortalClient(reqMap(item, 'vpn_portal_config.clients[]')),
    ],
  },
);

VpnPortalClient _parseVpnPortalClient(Map<dynamic, dynamic> data) =>
    VpnPortalClient(
      name: reqString(data['name'], 'vpn_portal_config.clients[].name'),
      virtualIp: reqString(
        data['virtual_ip'],
        'vpn_portal_config.clients[].virtual_ip',
      ),
      groups: optStringList(data['groups'], 'vpn_portal_config.clients[].groups'),
    );

SecureMode _parseSecureMode(Map<dynamic, dynamic> data) => SecureMode(
  enabled: optBool(data['enabled'], 'secure_mode.enabled') ?? true,
  localPrivateKey: optString(
    data['local_private_key'],
    'secure_mode.local_private_key',
  ),
  localPublicKey: optString(
    data['local_public_key'],
    'secure_mode.local_public_key',
  ),
);

ManagedCredential _parseManagedCredential(
  Map<dynamic, dynamic> data,
) => ManagedCredential(
  id: reqString(data['credential_id'], 'managed_credentials.credential_id'),
  secret: reqString(
    data['credential_secret'],
    'managed_credentials.credential_secret',
  ),
  expiryUnix: reqInt(data['expiry_unix'], 'managed_credentials.expiry_unix'),
  groups: optStringList(data['groups'], 'managed_credentials.groups'),
  allowRelay:
      optBool(data['allow_relay'], 'managed_credentials.allow_relay') ?? false,
  allowedProxyCidrs: optStringList(
    data['allowed_proxy_cidrs'],
    'managed_credentials.allowed_proxy_cidrs',
  ),
  reusable: optBool(data['reusable'], 'managed_credentials.reusable') ?? true,
);

DnsConfig _parseDns(Map<dynamic, dynamic> source) {
  final data = TomlTrackingMap(source);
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
      final zone = TomlTrackingMap(entry);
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
          final record = TomlTrackingMap(rawRecord);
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

NetworkFlags _parseFlags(TomlTrackingMap data) {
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
    String text =>
      int.tryParse(text) ??
          (throw FormatException('$field must be an integer')),
    _ => throw FormatException('$field must be an integer'),
  };

  return NetworkFlags(
    defaultProtocol: switch (optString(
      data['default_protocol'],
      'flags.default_protocol',
    )) {
      String protocol => _parseNodeProtocol(protocol) ?? NodeProtocol.tcp,
      null => NodeProtocol.tcp,
    },
    deviceName: optString(data['dev_name'], 'flags.dev_name') ?? '',
    enableEncryption:
        optBool(data['enable_encryption'], 'flags.enable_encryption') ?? true,
    enableIpv6: optBool(data['enable_ipv6'], 'flags.enable_ipv6') ?? true,
    mtu: parseOptionalInt(data['mtu'], 'flags.mtu') ?? 1380,
    latencyFirst:
        optBool(data['latency_first'], 'flags.latency_first') ?? false,
    enableExitNode:
        optBool(data['enable_exit_node'], 'flags.enable_exit_node') ?? false,
    proxyForwardBySystem:
        optBool(
          data['proxy_forward_by_system'],
          'flags.proxy_forward_by_system',
        ) ??
        false,
    noTun: optBool(data['no_tun'], 'flags.no_tun') ?? false,
    useSmoltcp: optBool(data['use_smoltcp'], 'flags.use_smoltcp') ?? false,
    relayNetworkWhitelist:
        optString(
          data['relay_network_whitelist'],
          'flags.relay_network_whitelist',
        ) ??
        '*',
    disableP2p: optBool(data['disable_p2p'], 'flags.disable_p2p') ?? false,
    p2pOnly: optBool(data['p2p_only'], 'flags.p2p_only') ?? false,
    lazyP2p: optBool(data['lazy_p2p'], 'flags.lazy_p2p') ?? false,
    relayAllPeerRpc:
        optBool(data['relay_all_peer_rpc'], 'flags.relay_all_peer_rpc') ??
        false,
    disableTcpHolePunching:
        optBool(
          data['disable_tcp_hole_punching'],
          'flags.disable_tcp_hole_punching',
        ) ??
        false,
    disableUdpHolePunching:
        optBool(
          data['disable_udp_hole_punching'],
          'flags.disable_udp_hole_punching',
        ) ??
        false,
    multiThread: optBool(data['multi_thread'], 'flags.multi_thread') ?? true,
    compressionAlgorithm: switch (optString(
      data['data_compress_algo'],
      'flags.data_compress_algo',
    )) {
      String algorithm => parseCompressionAlgorithm(algorithm),
      null => CompressionAlgorithm.none,
    },
    bindDevice: optBool(data['bind_device'], 'flags.bind_device') ?? true,
    enableKcpProxy:
        optBool(data['enable_kcp_proxy'], 'flags.enable_kcp_proxy') ?? false,
    disableKcpInput:
        optBool(data['disable_kcp_input'], 'flags.disable_kcp_input') ?? false,
    disableRelayKcp:
        optBool(data['disable_relay_kcp'], 'flags.disable_relay_kcp') ?? false,
    enableRelayForeignNetworkKcp:
        optBool(
          data['enable_relay_foreign_network_kcp'],
          'flags.enable_relay_foreign_network_kcp',
        ) ??
        false,
    acceptDns: optBool(data['accept_dns'], 'flags.accept_dns') ?? false,
    privateMode: optBool(data['private_mode'], 'flags.private_mode') ?? false,
    enableQuicProxy:
        optBool(data['enable_quic_proxy'], 'flags.enable_quic_proxy') ?? false,
    disableQuicInput:
        optBool(data['disable_quic_input'], 'flags.disable_quic_input') ??
        false,
    disableRelayQuic:
        optBool(data['disable_relay_quic'], 'flags.disable_relay_quic') ??
        false,
    enableRelayForeignNetworkQuic:
        optBool(
          data['enable_relay_foreign_network_quic'],
          'flags.enable_relay_foreign_network_quic',
        ) ??
        false,
    foreignRelayBpsLimit: parseOptionalInt(
      data['foreign_relay_bps_limit'],
      'flags.foreign_relay_bps_limit',
    ),
    multiThreadCount:
        parseOptionalInt(
          data['multi_thread_count'],
          'flags.multi_thread_count',
        ) ??
        2,
    encryptionAlgorithm: parseEncryptionAlgorithm(data['encryption_algorithm']),
    disableSymmetricHolePunching:
        optBool(
          data['disable_sym_hole_punching'],
          'flags.disable_sym_hole_punching',
        ) ??
        false,
    dnsZone:
        optString(data['tld_dns_zone'], 'flags.tld_dns_zone') ??
        defaultDnsDomain,
    quicListenPort: parseOptionalInt(
      data['quic_listen_port'],
      'flags.quic_listen_port',
    ),
    needP2p: optBool(data['need_p2p'], 'flags.need_p2p') ?? false,
    instanceReceiveBpsLimit: parseOptionalInt(
      data['instance_recv_bps_limit'],
      'flags.instance_recv_bps_limit',
    ),
    disableUpnp: optBool(data['disable_upnp'], 'flags.disable_upnp') ?? false,
    disableRelayData:
        optBool(data['disable_relay_data'], 'flags.disable_relay_data') ??
        false,
    preferPeerRelay:
        optBool(data['prefer_peer_relay'], 'flags.prefer_peer_relay') ?? false,
    enableUdpBroadcastRelay:
        optBool(
          data['enable_udp_broadcast_relay'],
          'flags.enable_udp_broadcast_relay',
        ) ??
        false,
    socketMark: parseOptionalInt(data['socket_mark'], 'flags.socket_mark'),
    enableUdpFec:
        optBool(data['enable_udp_fec'], 'flags.enable_udp_fec') ?? false,
    enableUdpFecKcp:
        optBool(data['enable_udp_fec_kcp'], 'flags.enable_udp_fec_kcp') ??
        false,
    enableUdpFecQuic:
        optBool(data['enable_udp_fec_quic'], 'flags.enable_udp_fec_quic') ??
        false,
  );
}
