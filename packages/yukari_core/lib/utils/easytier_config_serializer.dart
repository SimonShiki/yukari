import 'package:toml/toml.dart';

import '../models/models.dart';
import 'dns_name.dart';
import 'redact_uri.dart';

const _reservedTopLevelKeys = <String>{
  'dhcp',
  'dhcpv6',
  'ipv6_public_addr_provider',
  'ipv6_public_addr_auto',
  'network_identity',
  'listeners',
  'mapped_listeners',
  'exit_nodes',
  'peer',
  'proxy_network',
  'routes',
  'port_forward',
  'flags',
  'dns',
  'tcp_whitelist',
  'udp_whitelist',
  'stun_servers',
  'tcp_stun_servers',
  'stun_servers_v6',
  'managed_credentials',
  'hostname',
  'netns',
  'ipv4',
  'ipv6',
  'ipv6_public_addr_prefix',
  'vpn_portal_config',
  'socks5_proxy',
  'secure_mode',
  'acl',
  'credential_file',
};

const _reservedFlagKeys = <String>{
  'default_protocol',
  'dev_name',
  'enable_encryption',
  'enable_ipv6',
  'mtu',
  'latency_first',
  'enable_exit_node',
  'proxy_forward_by_system',
  'no_tun',
  'use_smoltcp',
  'relay_network_whitelist',
  'disable_p2p',
  'p2p_only',
  'lazy_p2p',
  'relay_all_peer_rpc',
  'disable_tcp_hole_punching',
  'disable_udp_hole_punching',
  'multi_thread',
  'data_compress_algo',
  'bind_device',
  'enable_kcp_proxy',
  'disable_kcp_input',
  'disable_relay_kcp',
  'enable_relay_foreign_network_kcp',
  'accept_dns',
  'private_mode',
  'enable_quic_proxy',
  'disable_quic_input',
  'disable_relay_quic',
  'enable_relay_foreign_network_quic',
  'multi_thread_count',
  'encryption_algorithm',
  'disable_sym_hole_punching',
  'tld_dns_zone',
  'need_p2p',
  'disable_upnp',
  'disable_relay_data',
  'prefer_peer_relay',
  'enable_udp_broadcast_relay',
  'enable_udp_fec',
  'enable_udp_fec_kcp',
  'enable_udp_fec_quic',
  'foreign_relay_bps_limit',
  'quic_listen_port',
  'instance_recv_bps_limit',
  'socket_mark',
};

String _serialize(Network network, {bool includeSecrets = true}) {
  final dns = _dns(network);
  final omitTldDnsZone = dns != null && dns.containsKey('domain');
  final configuration = <String, Object?>{
    'dhcp': network.dhcp && network.dhcpIpv4Cidr != null
        ? network.dhcpIpv4Cidr
        : network.dhcp,
    'dhcpv6': network.dhcpv6 && network.dhcpIpv6Cidr != null
        ? network.dhcpIpv6Cidr
        : network.dhcpv6,
    'ipv6_public_addr_provider': network.ipv6PublicAddressProvider,
    'ipv6_public_addr_auto': network.ipv6PublicAddressAuto,
    'network_identity': <String, Object?>{
      'network_name': network.networkName,
      if (includeSecrets && network.networkSecret != null)
        'network_secret': network.networkSecret,
    },
    'listeners': includeSecrets
        ? network.listeners
        : [for (final listener in network.listeners) redactUriString(listener)],
    'mapped_listeners': [
      for (final value in network.mappedListeners)
        (includeSecrets ? value : redactUriCredentials(value)).toString(),
    ],
    'exit_nodes': network.exitNodes,
    'peer': [
      for (final node in network.nodes)
        <String, Object?>{
          'uri': (includeSecrets ? node.url : redactUriCredentials(node.url))
              .toString(),
          if (node.publicKey != null) 'peer_public_key': node.publicKey,
        },
    ],
    'proxy_network': [
      for (final proxy in network.proxyNetworks)
        <String, Object?>{
          'cidr': proxy.cidr,
          if (proxy.mappedCidr != null) 'mapped_cidr': proxy.mappedCidr,
          if (proxy.allow.isNotEmpty) 'allow': proxy.allow,
        },
    ],
    // EasyTier reads an empty list here as an override: no peer routes.
    if (network.routes.isNotEmpty) 'routes': network.routes,
    'port_forward': [
      for (final forward in network.portForwards)
        <String, Object?>{
          'proto': forward.protocol,
          'bind_addr': forward.bindAddress,
          'dst_addr': forward.destinationAddress,
          if (forward.comment?.isNotEmpty ?? false) 'comment': forward.comment,
        },
    ],
    'flags': _flags(
      network.flags,
      network.additionalFlags,
      omitTldDnsZone: omitTldDnsZone,
    ),
    'dns': ?dns,
    'tcp_whitelist': network.tcpWhitelist,
    'udp_whitelist': network.udpWhitelist,
    // EasyTier reads an empty STUN list as disabling STUN.
    if (network.stunServers.isNotEmpty) 'stun_servers': network.stunServers,
    if (network.tcpStunServers.isNotEmpty)
      'tcp_stun_servers': network.tcpStunServers,
    if (network.stunServersV6.isNotEmpty)
      'stun_servers_v6': network.stunServersV6,
    'managed_credentials': [
      for (final credential in network.managedCredentials)
        <String, Object?>{
          'credential_id': credential.id,
          if (includeSecrets) 'credential_secret': credential.secret,
          'groups': credential.groups,
          'allow_relay': credential.allowRelay,
          'allowed_proxy_cidrs': credential.allowedProxyCidrs,
          'expiry_unix': credential.expiryUnix,
          'reusable': credential.reusable,
        },
    ],
    if (network.hostname != null) 'hostname': network.hostname,
    if (network.netNamespace != null) 'netns': network.netNamespace,
    if (network.ipv4 != null) 'ipv4': network.ipv4,
    if (network.ipv6 != null) 'ipv6': network.ipv6,
    if (network.ipv6PublicAddressPrefix != null)
      'ipv6_public_addr_prefix': network.ipv6PublicAddressPrefix,
    if (network.vpnPortal != null)
      'vpn_portal_config': _vpnPortal(
        network.vpnPortal!,
        includeSecrets: includeSecrets,
      ),
    if (network.socks5Proxy != null)
      'socks5_proxy':
          (includeSecrets
                  ? network.socks5Proxy!
                  : redactUriCredentials(network.socks5Proxy!))
              .toString(),
    if (network.secureMode != null)
      'secure_mode': _secureMode(
        network.secureMode!,
        includeSecrets: includeSecrets,
      ),
    if (network.acl != null)
      'acl': network.acl!.toJson(includeSecrets: includeSecrets),
    if (network.credentialFile != null)
      'credential_file': network.credentialFile,
  };
  for (final entry in network.additionalConfiguration.entries) {
    if (entry.key == 'instance_id' || entry.key == 'instance_name') continue;
    if (_reservedTopLevelKeys.contains(entry.key) ||
        configuration.containsKey(entry.key)) {
      throw StateError(
        'additionalConfiguration contains reserved key ${entry.key}',
      );
    }
    configuration[entry.key] = entry.value;
  }
  return TomlDocument.fromMap(configuration).toString();
}

Map<String, Object?>? _dns(Network network) {
  final domain = network.effectiveDnsDomain;
  final explicitDomain =
      !isDefaultDnsDomain(domain) ||
          (network.dns?.domain?.trim().isNotEmpty ?? false)
      ? domain
      : null;
  final zones = network.dns?.zones ?? const <DnsZone>[];
  if (explicitDomain == null && zones.isEmpty) return null;
  return <String, Object?>{
    'domain': ?explicitDomain,
    if (zones.isNotEmpty)
      'zone': [
        for (final zone in zones)
          <String, Object?>{
            'origin': zone.origin,
            'ttl': ?zone.ttl,
            'records': [
              for (final record in zone.records)
                <String, Object?>{
                  'name': record.name,
                  'type': record.type.wireName,
                  'ttl': ?record.ttl,
                  'value': record.value,
                },
            ],
          },
      ],
  };
}

Map<String, Object?> _flags(
  NetworkFlags flags,
  Map<String, Object?> additional, {
  required bool omitTldDnsZone,
}) {
  final values = <String, Object?>{
    'default_protocol': flags.defaultProtocol.name,
    'dev_name': flags.deviceName,
    'enable_encryption': flags.enableEncryption,
    'enable_ipv6': flags.enableIpv6,
    'mtu': flags.mtu,
    'latency_first': flags.latencyFirst,
    'enable_exit_node': flags.enableExitNode,
    'proxy_forward_by_system': flags.proxyForwardBySystem,
    'no_tun': flags.noTun,
    'use_smoltcp': flags.useSmoltcp,
    'relay_network_whitelist': flags.relayNetworkWhitelist,
    'disable_p2p': flags.disableP2p,
    'p2p_only': flags.p2pOnly,
    'lazy_p2p': flags.lazyP2p,
    'relay_all_peer_rpc': flags.relayAllPeerRpc,
    'disable_tcp_hole_punching': flags.disableTcpHolePunching,
    'disable_udp_hole_punching': flags.disableUdpHolePunching,
    'multi_thread': flags.multiThread,
    'data_compress_algo': _compressionAlgorithm(flags.compressionAlgorithm),
    'bind_device': flags.bindDevice,
    'enable_kcp_proxy': flags.enableKcpProxy,
    'disable_kcp_input': flags.disableKcpInput,
    'disable_relay_kcp': flags.disableRelayKcp,
    'enable_relay_foreign_network_kcp': flags.enableRelayForeignNetworkKcp,
    'accept_dns': flags.acceptDns,
    'private_mode': flags.privateMode,
    'enable_quic_proxy': flags.enableQuicProxy,
    'disable_quic_input': flags.disableQuicInput,
    'disable_relay_quic': flags.disableRelayQuic,
    'enable_relay_foreign_network_quic': flags.enableRelayForeignNetworkQuic,
    'multi_thread_count': flags.multiThreadCount,
    'encryption_algorithm': _encryptionAlgorithm(flags.encryptionAlgorithm),
    'disable_sym_hole_punching': flags.disableSymmetricHolePunching,
    if (!omitTldDnsZone) 'tld_dns_zone': flags.dnsZone,
    'need_p2p': flags.needP2p,
    'disable_upnp': flags.disableUpnp,
    'disable_relay_data': flags.disableRelayData,
    'prefer_peer_relay': flags.preferPeerRelay,
    'enable_udp_broadcast_relay': flags.enableUdpBroadcastRelay,
    'enable_udp_fec': flags.enableUdpFec,
    'enable_udp_fec_kcp': flags.enableUdpFecKcp,
    'enable_udp_fec_quic': flags.enableUdpFecQuic,
    if (flags.foreignRelayBpsLimit != null)
      'foreign_relay_bps_limit': flags.foreignRelayBpsLimit.toString(),
    if (flags.quicListenPort != null) 'quic_listen_port': flags.quicListenPort,
    if (flags.instanceReceiveBpsLimit != null)
      'instance_recv_bps_limit': flags.instanceReceiveBpsLimit.toString(),
    if (flags.socketMark != null) 'socket_mark': flags.socketMark,
  };
  for (final entry in additional.entries) {
    if (_reservedFlagKeys.contains(entry.key) ||
        values.containsKey(entry.key)) {
      throw StateError('additionalFlags contains reserved key ${entry.key}');
    }
    values[entry.key] = entry.value;
  }
  return values;
}

Map<String, Object?> _vpnPortal(
  VpnPortal portal, {
  bool includeSecrets = true,
}) => <String, Object?>{
  'enabled': portal.enabled,
  'wireguard_listen': portal.wireguardListen,
  if (includeSecrets && portal.wireguardPrivateKey != null)
    'wireguard_private_key': portal.wireguardPrivateKey,
  'clients': [
    for (final client in portal.clients)
      <String, Object?>{
        'name': client.name,
        'virtual_ip': client.virtualIp,
        'groups': client.groups,
      },
  ],
};

Map<String, Object?> _secureMode(
  SecureMode mode, {
  bool includeSecrets = true,
}) => <String, Object?>{
  'enabled': mode.enabled,
  if (includeSecrets && mode.localPrivateKey != null)
    'local_private_key': mode.localPrivateKey,
  if (mode.localPublicKey != null) 'local_public_key': mode.localPublicKey,
};

String _compressionAlgorithm(CompressionAlgorithm value) => switch (value) {
  CompressionAlgorithm.none => 'None',
  CompressionAlgorithm.zstd => 'Zstd',
  CompressionAlgorithm.lzo => 'Lzo',
};

String _encryptionAlgorithm(EncryptionAlgorithm value) => switch (value) {
  EncryptionAlgorithm.xor => 'xor',
  EncryptionAlgorithm.aesGcm => 'aes-gcm',
  EncryptionAlgorithm.aes256Gcm => 'aes-256-gcm',
  EncryptionAlgorithm.chacha20 => 'chacha20',
};

extension EasyTierNetworkSerialization on Network {
  String toEasyTierToml({bool includeSecrets = true}) =>
      _serialize(this, includeSecrets: includeSecrets);
}
