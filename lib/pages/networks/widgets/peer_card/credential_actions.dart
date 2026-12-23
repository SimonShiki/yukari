import 'package:material_ui/material_ui.dart';

import '../../../../controllers/networks/network_instance_controller.dart';
import '../../../../l10n/l10n.dart';
import '../../../../widgets/dialog/confirm_dialog.dart';
import 'credential_edit_dialog.dart';
import 'credential_renew_dialog.dart';

/// Opens the renew dialog and applies the selected duration.
Future<void> promptRenewCredential(
  BuildContext context,
  NetworkInstanceController controller,
  String credentialId,
) async {
  final credential = controller.credentialById(credentialId);
  if (credential == null) return;
  final duration = await showCredentialRenewDialog(
    context,
    credentialId: credential.id,
    expiryUnix: credential.expiryUnix,
    now: controller.currentTime,
  );
  if (duration == null || !context.mounted) return;
  await controller.renewCredential(credential.id, duration);
}

/// Opens the permission editor dialog and applies any changes.
Future<void> promptEditCredential(
  BuildContext context,
  NetworkInstanceController controller,
  String credentialId,
) async {
  final credential = controller.credentialById(credentialId);
  if (credential == null) return;
  final updated = await showCredentialEditDialog(
    context,
    credential: credential,
  );
  if (updated == null || !context.mounted) return;
  await controller.updateCredential(updated);
}

/// Asks for confirmation before revoking or removing a credential.
Future<void> promptRevokeCredential(
  BuildContext context,
  NetworkInstanceController controller,
  String credentialId, {
  required bool expired,
}) async {
  final l10n = context.l10n;
  final confirmed = await showConfirmDialog(
    context,
    icon: Icons.delete_outline_rounded,
    title: expired
        ? l10n.credentialCleanUpTitle(credentialId)
        : l10n.credentialRevokeTitle(credentialId),
    message: expired
        ? l10n.credentialCleanUpDescription(credentialId)
        : l10n.credentialRevokeDescription(credentialId),
    confirmLabel: expired ? l10n.credentialCleanUp : l10n.credentialRevoke,
    destructive: true,
  );
  if (!confirmed || !context.mounted) return;
  await controller.revokeCredential(credentialId);
}
