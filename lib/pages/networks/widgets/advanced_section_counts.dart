import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/utils/dns_name.dart';

import '../../../controllers/networks/network_editor_controller.dart';
import '../../../l10n/l10n.dart';

final _defaults = NetworkFlags();

/// Compact badge showing how many fields in an advanced section differ from
/// their defaults; hidden when zero.
class CustomizedCountBadge extends StatelessWidget {
  const CustomizedCountBadge({
    super.key,
    required this.controller,
    required this.sectionKey,
    required this.countOf,
  });

  final NetworkEditorController controller;
  final String sectionKey;
  final int Function(Network network) countOf;

  @override
  Widget build(BuildContext context) {
    final signal = controller.select<int>('customized.$sectionKey', countOf, 0);
    return SignalBuilder(
      builder: (context) {
        final count = signal.value;
        if (count == 0) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        return Badge(
          backgroundColor: colors.secondaryContainer,
          textColor: colors.onSecondaryContainer,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          label: Text(
            context.l10n.advancedCustomizedCount(count),
            style: theme.textTheme.labelSmall,
          ),
        );
      },
    );
  }
}

int _bools(Iterable<bool> changed) => changed.where((v) => v).length;

int countServicesCustomized(Network n) => _bools([
  n.socks5Proxy != null,
  n.flags.deviceName.trim().isNotEmpty,
  (n.netNamespace ?? '').trim().isNotEmpty,
  n.flags.noTun != _defaults.noTun,
]);

int countLocalListenersCustomized(Network n) => n.listeners.length;

int countRoutingCustomized(Network n) => _bools([
  n.proxyNetworks.isNotEmpty,
  n.flags.enableExitNode != _defaults.enableExitNode,
  n.routes.isNotEmpty,
  n.exitNodes.isNotEmpty,
  n.flags.proxyForwardBySystem != _defaults.proxyForwardBySystem,
  n.portForwards.isNotEmpty,
]);

int countFlagsCustomized(Network n) {
  final f = n.flags;
  return _bools([
    f.enableEncryption != _defaults.enableEncryption,
    f.enableIpv6 != _defaults.enableIpv6,
    f.latencyFirst != _defaults.latencyFirst,
    f.multiThread != _defaults.multiThread,
    f.enableKcpProxy != _defaults.enableKcpProxy,
    f.enableQuicProxy != _defaults.enableQuicProxy,
    f.enableUdpFec != _defaults.enableUdpFec,
    f.enableUdpFecKcp != _defaults.enableUdpFecKcp,
    f.enableUdpFecQuic != _defaults.enableUdpFecQuic,
    f.acceptDns != _defaults.acceptDns,
    f.acceptDns && n.effectiveDnsDomain != defaultDnsDomain,
    f.mtu != _defaults.mtu,
  ]);
}

int countDnsZonesCustomized(Network n) => n.dns?.zones.length ?? 0;

int countSecurityCustomized(Network n) =>
    (n.secureMode?.enabled ?? false) ? 1 : 0;

int countP2pCustomized(Network n) {
  final f = n.flags;
  return _bools([
    f.disableP2p != _defaults.disableP2p,
    f.p2pOnly != _defaults.p2pOnly,
    f.lazyP2p != _defaults.lazyP2p,
    f.needP2p != _defaults.needP2p,
    f.disableUdpHolePunching != _defaults.disableUdpHolePunching,
    f.disableTcpHolePunching != _defaults.disableTcpHolePunching,
    f.disableSymmetricHolePunching != _defaults.disableSymmetricHolePunching,
    f.disableUpnp != _defaults.disableUpnp,
    f.bindDevice != _defaults.bindDevice,
  ]);
}

int countRelayCustomized(Network n) {
  final f = n.flags;
  return _bools([
    f.relayNetworkWhitelist != _defaults.relayNetworkWhitelist,
    f.relayAllPeerRpc != _defaults.relayAllPeerRpc,
    f.disableRelayData != _defaults.disableRelayData,
    f.preferPeerRelay != _defaults.preferPeerRelay,
    f.disableRelayKcp != _defaults.disableRelayKcp,
    f.enableRelayForeignNetworkKcp != _defaults.enableRelayForeignNetworkKcp,
    f.disableRelayQuic != _defaults.disableRelayQuic,
    f.enableRelayForeignNetworkQuic != _defaults.enableRelayForeignNetworkQuic,
    f.enableUdpBroadcastRelay != _defaults.enableUdpBroadcastRelay,
    f.foreignRelayBpsLimit != _defaults.foreignRelayBpsLimit,
  ]);
}

int countAccessCustomized(Network n) => _bools([
  n.flags.privateMode != _defaults.privateMode,
  n.tcpWhitelist.isNotEmpty,
  n.udpWhitelist.isNotEmpty,
  n.acl != null,
]);

int countMappedListenersCustomized(Network n) => n.mappedListeners.length;

int countStunCustomized(Network n) => _bools([
  n.stunServers.isNotEmpty,
  n.tcpStunServers.isNotEmpty,
  n.stunServersV6.isNotEmpty,
]);

int countPublicIpv6Customized(Network n) => _bools([
  n.ipv6PublicAddressAuto,
  n.ipv6PublicAddressProvider,
  (n.ipv6PublicAddressPrefix ?? '').trim().isNotEmpty,
]);

int countVpnPortalCustomized(Network n) =>
    ((n.vpnPortal?.enabled ?? false) ? 1 : 0) +
    (n.vpnPortal?.clients.length ?? 0);

int countTuningCustomized(Network n) {
  final f = n.flags;
  return _bools([
    f.defaultProtocol != _defaults.defaultProtocol,
    f.encryptionAlgorithm != _defaults.encryptionAlgorithm,
    f.compressionAlgorithm != _defaults.compressionAlgorithm,
    f.multiThreadCount != _defaults.multiThreadCount,
    f.instanceReceiveBpsLimit != _defaults.instanceReceiveBpsLimit,
    f.useSmoltcp != _defaults.useSmoltcp,
    f.socketMark != _defaults.socketMark,
  ]);
}
