import 'package:material_ui/material_ui.dart';

import '../../../../l10n/l10n.dart';
import '../../../../widgets/context_menu/m3e_context_menu.dart';

/// Context menu for managing a matched or unmatched managed credential lease.
class CredentialContextMenu extends StatelessWidget {
  const CredentialContextMenu({
    super.key,
    required this.credentialId,
    required this.builder,
    this.onShowQr,
    this.onRenew,
    this.onEdit,
    this.onRevoke,
    this.expired = false,
    this.busy = false,
  });

  final String credentialId;
  final VoidCallback? onShowQr;
  final VoidCallback? onRenew;
  final VoidCallback? onEdit;
  final VoidCallback? onRevoke;
  final bool expired;
  final bool busy;
  final Widget Function(BuildContext context, Widget menuButton) builder;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return M3EContextMenu(
      tooltip: l10n.cardMoreOptions(credentialId),
      actions: [
        if (onShowQr != null)
          M3EMenuAction(
            icon: Icons.qr_code_2_rounded,
            label: l10n.credentialShowQr,
            onPressed: busy ? null : onShowQr,
          ),
        M3EMenuAction(
          icon: Icons.more_time_rounded,
          label: l10n.credentialRenew,
          onPressed: busy ? null : onRenew,
        ),
        M3EMenuAction(
          icon: Icons.tune_rounded,
          label: l10n.credentialEditPermissions,
          onPressed: busy ? null : onEdit,
        ),
        M3EMenuAction(
          icon: Icons.delete_outline_rounded,
          label: expired ? l10n.credentialCleanUp : l10n.credentialRevoke,
          onPressed: busy ? null : onRevoke,
          destructive: true,
        ),
      ],
      builder: builder,
    );
  }
}
