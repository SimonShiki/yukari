import 'package:material_ui/material_ui.dart';
import 'package:yukari_core/models/network_components.dart';

import '../../../../l10n/l10n.dart';
import '../../../../models/peer_lease_info.dart';
import '../../../../utils/credential_format.dart';
import '../../../../widgets/metadata_chip/metadata_chip.dart';
import '../../../../widgets/overflow_text/overflow_text.dart';
import 'credential_context_menu.dart';
import 'peer_tag_chip.dart';

/// Displays a pending or expired managed credential not matched to an online peer.
class UnmatchedCredentialCard extends StatelessWidget {
  const UnmatchedCredentialCard({
    super.key,
    required this.credential,
    required this.now,
    this.onShowQr,
    this.onRenew,
    this.onEdit,
    this.onRevoke,
    this.busy = false,
  });

  final ManagedCredential credential;
  final DateTime now;
  final VoidCallback? onShowQr;
  final VoidCallback? onRenew;
  final VoidCallback? onEdit;
  final VoidCallback? onRevoke;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final textScaler = MediaQuery.textScalerOf(context);
    final lease = PeerLeaseInfo.fromCredential(credential);
    final expired = lease.isExpiredAt(now);
    final (badgeBg, badgeFg, statusLabel) = expired
        ? (
            colors.errorContainer,
            colors.onErrorContainer,
            l10n.credentialStatusExpired,
          )
        : (
            colors.surfaceContainerHighest,
            colors.onSurfaceVariant,
            l10n.credentialStatusPending,
          );

    return CredentialContextMenu(
      credentialId: credential.id,
      expired: expired,
      busy: busy,
      onShowQr: onShowQr,
      onRenew: onRenew,
      onEdit: onEdit,
      onRevoke: onRevoke,
      builder: (context, menuButton) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: textScaler.scale(64)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OverflowText(credential.id, style: textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        PeerTagChip(
                          tag: buildUnmatchedLeaseTag(lease, l10n, now),
                        ),
                        for (final group in credential.groups)
                          MetadataChip('#$group'),
                        if (!credential.reusable)
                          MetadataChip(l10n.credentialOneTime),
                        if (credential.allowRelay)
                          MetadataChip(l10n.credentialRelayAllowed),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Badge(
                backgroundColor: badgeBg,
                textColor: badgeFg,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                label: Text(statusLabel, style: textTheme.labelSmall),
              ),
              const SizedBox(width: 4),
              menuButton,
            ],
          ),
        ),
      ),
    );
  }
}
