import 'package:material_ui/material_ui.dart';
import 'package:yukari_core/models/models.dart';

import '../../../controllers/networks/network_editor_controller.dart';
import '../../../l10n/l10n.dart';
import 'advanced_access_section.dart';
import 'advanced_dns_zones_section.dart';
import 'advanced_flags_section.dart';
import 'advanced_p2p_section.dart';
import 'advanced_public_ipv6_section.dart';
import 'advanced_relay_section.dart';
import 'advanced_routing_section.dart';
import 'advanced_section_counts.dart';
import 'advanced_security_section.dart';
import 'advanced_services_section.dart';
import 'advanced_stun_section.dart';
import 'advanced_tuning_section.dart';
import 'advanced_vpn_portal_section.dart';
import 'listener_section.dart';

typedef AdvancedSectionEntry = ({
  String keywords,
  Widget Function(bool? forceExpanded) build,
});

/// Builds the 14 searchable section entries displayed in the Advanced tab.
List<AdvancedSectionEntry> buildAdvancedSectionEntries(
  NetworkEditorController c,
  AppLocalizations l10n,
) {
  Widget badge(String key, int Function(Network) countOf) =>
      CustomizedCountBadge(controller: c, sectionKey: key, countOf: countOf);
  String kw(List<String> parts) => parts.join(' ').toLowerCase();

  return [
    (
      keywords: kw([
        l10n.advancedNetworkServices,
        l10n.advancedNetworkServicesDescription,
        l10n.advancedSocks5Proxy,
        l10n.advancedTunDeviceName,
        l10n.advancedNetNamespace,
        l10n.advancedNoTun,
        'socks5 tun namespace',
      ]),
      build: (expanded) => AdvancedServicesSection(
        controller: c,
        badge: badge('services', countServicesCustomized),
        forceExpanded: expanded,
      ),
    ),
    (
      keywords: kw([
        l10n.networkListeners,
        l10n.networkListenersDescription,
        'listener port tcp udp ws quic',
      ]),
      build: (expanded) => EditorListenerSection(
        controller: c,
        list: ListenerList.local,
        title: l10n.networkListeners,
        description: l10n.networkListenersDescription,
        collapsible: false,
        badge: badge('localListeners', countLocalListenersCustomized),
        forceExpanded: expanded,
      ),
    ),
    (
      keywords: kw([
        l10n.advancedRouting,
        l10n.advancedRoutingDescription,
        l10n.advancedSubnetProxy,
        l10n.advancedManualRoutes,
        l10n.advancedExitNodes,
        l10n.advancedEnableExitNode,
        l10n.advancedSystemForwarding,
        l10n.advancedPortForwarding,
        'route proxy exit node forward',
      ]),
      build: (expanded) => AdvancedRoutingSection(
        controller: c,
        badge: badge('routing', countRoutingCustomized),
        forceExpanded: expanded,
      ),
    ),
    (
      keywords: kw([
        l10n.advancedNetworkFlags,
        l10n.advancedNetworkFlagsDescription,
        l10n.advancedEnableEncryption,
        l10n.advancedEnableIpv6,
        l10n.advancedLatencyFirst,
        l10n.advancedMultiThread,
        l10n.advancedKcpProxy,
        l10n.advancedQuicProxy,
        l10n.advancedUdpFec,
        l10n.advancedMagicDns,
        l10n.advancedDnsSuffix,
        l10n.advancedMtuHelper,
        'mtu kcp quic fec dns ipv6 encryption latency',
      ]),
      build: (expanded) => AdvancedFlagsSection(
        controller: c,
        badge: badge('flags', countFlagsCustomized),
        forceExpanded: expanded,
      ),
    ),
    (
      keywords: kw([
        l10n.advancedDnsZones,
        l10n.advancedDnsZonesDescription,
        'dns zone record',
      ]),
      build: (expanded) => AdvancedDnsZonesSection(
        controller: c,
        badge: badge('dnsZones', countDnsZonesCustomized),
        forceExpanded: expanded,
      ),
    ),
    (
      keywords: kw([
        l10n.advancedSecurity,
        l10n.advancedSecurityDescription,
        l10n.advancedSecureMode,
        l10n.advancedPrivateKey,
        l10n.advancedPublicKey,
        'key ed25519 auth',
      ]),
      build: (expanded) => AdvancedSecuritySection(
        controller: c,
        badge: badge('security', countSecurityCustomized),
        forceExpanded: expanded,
      ),
    ),
    (
      keywords: kw([
        l10n.advancedP2p,
        l10n.advancedP2pDescription,
        l10n.advancedDisableP2p,
        l10n.advancedP2pOnly,
        l10n.advancedLazyP2p,
        l10n.advancedNeedP2p,
        l10n.advancedDisableUpnp,
        l10n.advancedBindDevice,
        'p2p nat upnp hole punching',
      ]),
      build: (expanded) => AdvancedP2pSection(
        controller: c,
        badge: badge('p2p', countP2pCustomized),
        forceExpanded: expanded,
      ),
    ),
    (
      keywords: kw([
        l10n.advancedRelay,
        l10n.advancedRelayDescription,
        l10n.advancedRelayWhitelist,
        l10n.advancedUdpBroadcastRelay,
        l10n.advancedForeignRelayLimit,
        'relay rpc broadcast',
      ]),
      build: (expanded) => AdvancedRelaySection(
        controller: c,
        badge: badge('relay', countRelayCustomized),
        forceExpanded: expanded,
      ),
    ),
    (
      keywords: kw([
        l10n.advancedAccessControl,
        l10n.advancedAccessControlDescription,
        l10n.advancedPrivateMode,
        l10n.advancedTcpWhitelist,
        l10n.advancedUdpWhitelist,
        l10n.advancedAcl,
        'acl firewall whitelist private mode',
      ]),
      build: (expanded) => AdvancedAccessSection(
        controller: c,
        badge: badge('access', countAccessCustomized),
        forceExpanded: expanded,
      ),
    ),
    (
      keywords: kw([
        l10n.advancedMappedListeners,
        l10n.advancedMappedListenersDescription,
        'mapped listener',
      ]),
      build: (expanded) => EditorListenerSection(
        controller: c,
        list: ListenerList.mapped,
        title: l10n.advancedMappedListeners,
        description: l10n.advancedMappedListenersDescription,
        badge: badge('mappedListeners', countMappedListenersCustomized),
        forceExpanded: expanded,
      ),
    ),
    (
      keywords: kw([
        l10n.advancedStunServers,
        l10n.advancedStunDescription,
        l10n.advancedTcpStunServers,
        l10n.advancedIpv6StunServers,
        'stun',
      ]),
      build: (expanded) => AdvancedStunSection(
        controller: c,
        badge: badge('stun', countStunCustomized),
        forceExpanded: expanded,
      ),
    ),
    (
      keywords: kw([
        l10n.advancedPublicIpv6,
        l10n.advancedPublicIpv6Description,
        l10n.advancedAutoPublicIpv6,
        l10n.advancedSharePublicIpv6,
        l10n.advancedSharedSubnet,
        'ipv6 public subnet',
      ]),
      build: (expanded) => AdvancedPublicIpv6Section(
        controller: c,
        badge: badge('publicIpv6', countPublicIpv6Customized),
        forceExpanded: expanded,
      ),
    ),
    (
      keywords: kw([
        l10n.advancedVpnPortal,
        l10n.advancedVpnPortalDescription,
        l10n.advancedEnableVpnPortal,
        l10n.advancedWireguardListen,
        'vpn portal wireguard',
      ]),
      build: (expanded) => AdvancedVpnPortalSection(
        controller: c,
        badge: badge('vpnPortal', countVpnPortalCustomized),
        forceExpanded: expanded,
      ),
    ),
    (
      keywords: kw([
        l10n.advancedTuning,
        l10n.advancedTuningDescription,
        l10n.advancedDefaultProtocol,
        l10n.advancedEncryptionAlgorithm,
        l10n.advancedCompression,
        l10n.advancedThreadCount,
        l10n.advancedReceiveLimit,
        l10n.advancedSmoltcp,
        l10n.advancedSocketMark,
        'protocol encryption compression zstd lzo smoltcp thread mark',
      ]),
      build: (expanded) => AdvancedTuningSection(
        controller: c,
        badge: badge('tuning', countTuningCustomized),
        forceExpanded: expanded,
      ),
    ),
  ];
}
