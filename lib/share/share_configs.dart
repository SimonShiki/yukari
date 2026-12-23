import 'package:yukari_core/diagnostics/validation_rules.dart';
import 'package:yukari_core/models/network.dart';
import 'package:yukari_core/models/network_components.dart';
import 'package:yukari_core/models/network_flags.dart';
import 'package:yukari_core/models/node.dart';
import 'package:yukari_core/utils/dns_name.dart';

import 'share_cidr.dart';
import 'share_document.dart';

part 'share_configs_codec.dart';

const int _defaultMtu = 1380;
const int _maxStunServersPerList = 16;

/// Essential join settings and optional network configs carried in a share.
///
/// Essential settings (address family/CIDR, encryption, secure/private mode)
/// travel automatically when non-default so the scanner can join immediately.
/// Optional settings (Magic DNS, transport flags, custom STUN) are opt-in.
/// Device identity (`hostname`, `deviceName`) and private keys stay local.
final class SharedConfigs {
  const SharedConfigs({
    this.dhcp = true,
    this.dhcpIpv4Cidr,
    this.dhcpv6 = false,
    this.dhcpIpv6Cidr,
    this.enableIpv6 = true,
    this.enableEncryption = true,
    this.encryptionAlgorithm = EncryptionAlgorithm.aesGcm,
    this.secureMode = false,
    this.privateMode = false,
    this.acceptDns = false,
    this.dnsZone,
    this.noTun = false,
    this.mtu,
    this.compressionAlgorithm = CompressionAlgorithm.none,
    this.defaultProtocol = NodeProtocol.tcp,
    this.latencyFirst = false,
    this.useSmoltcp = false,
    this.enableKcpProxy = false,
    this.enableQuicProxy = false,
    this.enableUdpFec = false,
    this.disableP2p = false,
    this.p2pOnly = false,
    this.relayAllPeerRpc = false,
    this.stunServers = const [],
    this.tcpStunServers = const [],
    this.stunServersV6 = const [],
  });

  // Essential join settings
  final bool dhcp;
  final String? dhcpIpv4Cidr;
  final bool dhcpv6;
  final String? dhcpIpv6Cidr;
  final bool enableIpv6;
  final bool enableEncryption;
  final EncryptionAlgorithm encryptionAlgorithm;
  final bool secureMode;
  final bool privateMode;

  // Optional: Magic DNS
  final bool acceptDns;
  final String? dnsZone;

  // Optional: Tunnel & transport
  final bool noTun;
  final int? mtu;
  final CompressionAlgorithm compressionAlgorithm;
  final NodeProtocol defaultProtocol;
  final bool latencyFirst;
  final bool useSmoltcp;
  final bool enableKcpProxy;
  final bool enableQuicProxy;
  final bool enableUdpFec;
  final bool disableP2p;
  final bool p2pOnly;
  final bool relayAllPeerRpc;

  // Optional: Custom STUN
  final List<String> stunServers;
  final List<String> tcpStunServers;
  final List<String> stunServersV6;

  bool get hasEssentialNonDefaults =>
      !dhcp ||
      dhcpIpv4Cidr != null ||
      dhcpv6 ||
      dhcpIpv6Cidr != null ||
      !enableIpv6 ||
      !enableEncryption ||
      encryptionAlgorithm != EncryptionAlgorithm.aesGcm ||
      secureMode ||
      privateMode;

  bool get hasDns => acceptDns || dnsZone != null;

  bool get hasTransport =>
      noTun ||
      mtu != null ||
      compressionAlgorithm != CompressionAlgorithm.none ||
      defaultProtocol != NodeProtocol.tcp ||
      latencyFirst ||
      useSmoltcp ||
      enableKcpProxy ||
      enableQuicProxy ||
      enableUdpFec ||
      disableP2p ||
      p2pOnly ||
      relayAllPeerRpc;

  bool get hasStun =>
      stunServers.isNotEmpty ||
      tcpStunServers.isNotEmpty ||
      stunServersV6.isNotEmpty;

  bool get hasOptionalConfigs => hasDns || hasTransport || hasStun;

  bool get isEmpty => !hasEssentialNonDefaults && !hasOptionalConfigs;

  Map<String, Object?> toJson() => _configsToJson(this);
}

bool hasDnsConfigs(Network network) {
  final flags = network.flags;
  return !flags.noTun && flags.acceptDns;
}

bool hasTransportConfigs(Network network) {
  final flags = network.flags;
  return flags.noTun ||
      flags.mtu != _defaultMtu ||
      flags.compressionAlgorithm != CompressionAlgorithm.none ||
      flags.defaultProtocol != NodeProtocol.tcp ||
      flags.latencyFirst ||
      flags.useSmoltcp ||
      flags.enableKcpProxy ||
      flags.enableQuicProxy ||
      flags.enableUdpFec ||
      flags.disableP2p ||
      flags.p2pOnly ||
      flags.relayAllPeerRpc;
}

bool hasStunConfigs(Network network) =>
    network.stunServers.isNotEmpty ||
    network.tcpStunServers.isNotEmpty ||
    network.stunServersV6.isNotEmpty;

/// Extracts essential join configs plus any opted-in optional config groups.
SharedConfigs? configsOf(
  Network network, {
  bool includeDns = false,
  bool includeTransport = false,
  bool includeStun = false,
  bool forceSecureMode = false,
}) {
  final flags = network.flags;
  final addr = effectiveAddressFamilyOf(network);
  final noTun = includeTransport && flags.noTun;
  final acceptDns = includeDns && flags.acceptDns && !noTun;

  final configs = SharedConfigs(
    dhcp: addr.dhcp,
    dhcpIpv4Cidr: addr.dhcpIpv4Cidr,
    dhcpv6: flags.enableIpv6 && addr.dhcpv6,
    dhcpIpv6Cidr: flags.enableIpv6 ? addr.dhcpIpv6Cidr : null,
    enableIpv6: flags.enableIpv6,
    enableEncryption: flags.enableEncryption,
    encryptionAlgorithm: flags.encryptionAlgorithm,
    secureMode: forceSecureMode || (network.secureMode?.enabled ?? false),
    privateMode: flags.privateMode,
    acceptDns: acceptDns,
    dnsZone: acceptDns ? _zoneToShare(network.effectiveDnsDomain) : null,
    noTun: noTun,
    mtu:
        includeTransport &&
            flags.mtu != _defaultMtu &&
            flags.mtu >= 576 &&
            flags.mtu <= 65535
        ? flags.mtu
        : null,
    compressionAlgorithm: includeTransport
        ? flags.compressionAlgorithm
        : CompressionAlgorithm.none,
    defaultProtocol: includeTransport
        ? flags.defaultProtocol
        : NodeProtocol.tcp,
    latencyFirst: includeTransport && flags.latencyFirst,
    useSmoltcp: includeTransport && flags.useSmoltcp,
    enableKcpProxy: includeTransport && flags.enableKcpProxy,
    enableQuicProxy: includeTransport && flags.enableQuicProxy,
    enableUdpFec: includeTransport && flags.enableUdpFec,
    disableP2p: includeTransport && flags.disableP2p,
    p2pOnly: includeTransport && flags.p2pOnly,
    relayAllPeerRpc: includeTransport && flags.relayAllPeerRpc,
    stunServers: includeStun ? _validStunList(network.stunServers) : const [],
    tcpStunServers: includeStun
        ? _validStunList(network.tcpStunServers)
        : const [],
    stunServersV6: includeStun
        ? _validStunList(network.stunServersV6)
        : const [],
  );
  return configs.isEmpty ? null : configs;
}

/// Applies [configs] onto [network], leaving unshared fields at defaults.
void applyConfigs(Network network, SharedConfigs configs) {
  network
    ..dhcp = configs.dhcp
    ..dhcpIpv4Cidr = configs.dhcpIpv4Cidr
    ..dhcpv6 = configs.dhcpv6
    ..dhcpIpv6Cidr = configs.dhcpIpv6Cidr;

  if (configs.secureMode) {
    network.secureMode = SecureMode(enabled: true);
  }

  network.flags
    ..enableIpv6 = configs.enableIpv6
    ..enableEncryption = configs.enableEncryption
    ..encryptionAlgorithm = configs.encryptionAlgorithm
    ..privateMode = configs.privateMode
    ..noTun = configs.noTun
    ..acceptDns = configs.acceptDns
    ..compressionAlgorithm = configs.compressionAlgorithm
    ..defaultProtocol = configs.defaultProtocol
    ..latencyFirst = configs.latencyFirst
    ..useSmoltcp = configs.useSmoltcp
    ..enableKcpProxy = configs.enableKcpProxy
    ..enableQuicProxy = configs.enableQuicProxy
    ..enableUdpFec = configs.enableUdpFec
    ..disableP2p = configs.disableP2p
    ..p2pOnly = configs.p2pOnly
    ..relayAllPeerRpc = configs.relayAllPeerRpc;

  if (configs.mtu case final mtu?) network.flags.mtu = mtu;

  if (configs.dnsZone case final zone?) {
    network.flags.dnsZone = zone;
    if (isDefaultDnsDomain(zone) && (network.dns?.zones.isEmpty ?? true)) {
      network.dns = null;
    } else {
      final dns = network.dns ??= DnsConfig();
      dns.domain = zone;
    }
  }

  if (configs.stunServers.isNotEmpty) {
    network.stunServers = List.of(configs.stunServers);
  }
  if (configs.tcpStunServers.isNotEmpty) {
    network.tcpStunServers = List.of(configs.tcpStunServers);
  }
  if (configs.stunServersV6.isNotEmpty) {
    network.stunServersV6 = List.of(configs.stunServersV6);
  }
}

List<String> _validStunList(List<String> raw) => [
  for (final server in raw)
    if (server.trim().isNotEmpty && isValidStunServer(server.trim()))
      server.trim(),
].take(_maxStunServersPerList).toList();
