import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/l10n.dart';
import '../../../../models/peer_lease_info.dart';
import '../../../../utils/credential_format.dart';
import '../../../../widgets/dialog/confirm_dialog.dart';
import '../../../../widgets/duration_picker/lease_duration_picker.dart';

/// Prompts for a duration to extend [credentialId]'s lease.
Future<Duration?> showCredentialRenewDialog(
  BuildContext context, {
  required String credentialId,
  required int expiryUnix,
  DateTime? now,
}) => showDialog<Duration>(
  context: context,
  useRootNavigator: false,
  builder: (context) => _CredentialRenewDialog(
    credentialId: credentialId,
    expiryUnix: expiryUnix,
    now: now ?? DateTime.now(),
  ),
);

class _CredentialRenewDialog extends StatefulWidget {
  const _CredentialRenewDialog({
    required this.credentialId,
    required this.expiryUnix,
    required this.now,
  });

  final String credentialId;
  final int expiryUnix;
  final DateTime now;

  @override
  State<_CredentialRenewDialog> createState() => _CredentialRenewDialogState();
}

class _CredentialRenewDialogState extends State<_CredentialRenewDialog> {
  final _formKey = GlobalKey<FormState>();
  Duration? _duration = const Duration(hours: 24);

  void _confirm() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final duration = _duration;
    if (duration == null) return;
    Navigator.of(context).pop(duration);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final lease = PeerLeaseInfo(
      credentialId: widget.credentialId,
      expiryUnix: widget.expiryUnix,
    );
    final expiryText = switch (lease.expiresAt) {
      null => l10n.credentialExpiresNever,
      final time when lease.isExpiredAt(widget.now) => l10n.credentialExpiredAt(
        formatLeaseExpiryTimestamp(time),
      ),
      final time => l10n.credentialExpiresAt(formatLeaseExpiryTimestamp(time)),
    };

    return AlertDialog(
      icon: const Icon(Icons.more_time_rounded),
      title: Text(l10n.credentialRenewTitle(widget.credentialId)),
      content: SizedBox(
        width: dialogContentWidth(context),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Text(
                  expiryText,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                LeaseDurationPicker(
                  label1h: l10n.credentialRenewPreset1h,
                  label24h: l10n.credentialRenewPreset24h,
                  label7d: l10n.credentialRenewPreset7d,
                  onChanged: (value) => _duration = value,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        M3EButton(
          style: M3EButtonStyle.text,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        M3EButton(
          style: M3EButtonStyle.filled,
          onPressed: _confirm,
          child: Text(l10n.credentialRenewConfirm),
        ),
      ],
    );
  }
}
