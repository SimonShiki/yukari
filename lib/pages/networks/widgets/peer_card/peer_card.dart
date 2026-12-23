import 'package:material_ui/material_ui.dart';
import 'package:yukari_core/models/peer.dart';

import '../../../../models/peer_card_data.dart';
import '../../../../widgets/metadata_chip/metadata_chip.dart';
import '../../../../widgets/overflow_text/overflow_text.dart';
import 'credential_context_menu.dart';
import 'peer_tag_chip.dart';

class PeerCard extends StatelessWidget {
  const PeerCard({
    super.key,
    required this.data,
    this.onShowLeaseQr,
    this.onRenewLease,
    this.onEditLease,
    this.onRevokeLease,
    this.leaseExpired = false,
    this.leaseActionsBusy = false,
  });

  final PeerCardData data;
  final VoidCallback? onShowLeaseQr;
  final VoidCallback? onRenewLease;
  final VoidCallback? onEditLease;
  final VoidCallback? onRevokeLease;
  final bool leaseExpired;
  final bool leaseActionsBusy;

  @override
  Widget build(BuildContext context) {
    final lease = data.lease;
    final hasMenu =
        lease != null &&
        (onShowLeaseQr != null ||
            onRenewLease != null ||
            onEditLease != null ||
            onRevokeLease != null);
    if (!hasMenu) return _buildContent(context);
    return CredentialContextMenu(
      credentialId: lease.credentialId,
      expired: leaseExpired,
      busy: leaseActionsBusy,
      onShowQr: onShowLeaseQr,
      onRenew: onRenewLease,
      onEdit: onEditLease,
      onRevoke: onRevokeLease,
      builder: (context, menuButton) => _buildContent(
        context,
        menuButton: menuButton,
      ),
    );
  }

  Widget _buildContent(BuildContext context, {Widget? menuButton}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final textScaler = MediaQuery.textScalerOf(context);
    final (
      connectionBackground,
      connectionForeground,
    ) = switch (data.connectionType) {
      PeerConnectionType.local => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      PeerConnectionType.direct => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      PeerConnectionType.relay => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
    };

    // The minimum preserves alignment while allowing both IP families to wrap.
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: textScaler.scale(64)),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 8, menuButton == null ? 16 : 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Headline: the name, with latency as its status.
                  Row(
                    children: [
                      Flexible(
                        child: OverflowText(
                          data.hostname,
                          style: textTheme.titleMedium,
                        ),
                      ),
                      if (!data.isSelf && data.latencyMs != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          '${data.latencyMs} ms',
                          style: textTheme.labelMedium?.copyWith(
                            color: data.getLatencyColor(colors),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  // Supporting text can wrap when both address families exist.
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (data.virtualIpv4 case final ip?)
                        SelectableText(
                          ip,
                          style: textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      if (data.virtualIpv6 case final ip?)
                        SelectableText(
                          ip,
                          style: textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      for (final protocol in data.protocols)
                        MetadataChip.protocol(protocol),
                      for (final tag in data.tags) PeerTagChip(tag: tag),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Badge(
              backgroundColor: connectionBackground,
              textColor: connectionForeground,
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 4,
              ),
              label: Text(data.connectionStatus, style: textTheme.labelSmall),
            ),
            if (menuButton != null) ...[
              const SizedBox(width: 4),
              menuButton,
            ],
          ],
        ),
      ),
    );
  }
}
