import 'package:material_ui/material_ui.dart';

import '../../../../l10n/l10n.dart';
import '../../../../models/peer_lease_info.dart';
import '../../../../utils/credential_format.dart';
import '../../../../widgets/dialog/confirm_dialog.dart';

enum _RenewChoice { h1, h24, d7, custom }

enum _DurationUnit { minutes, hours, days }

const _maxCustomDays = 3650;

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
  final _amountController = TextEditingController(text: '12');
  _RenewChoice _choice = _RenewChoice.h24;
  _DurationUnit _unit = _DurationUnit.hours;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  int get _maxForUnit => switch (_unit) {
    _DurationUnit.minutes => _maxCustomDays * 24 * 60,
    _DurationUnit.hours => _maxCustomDays * 24,
    _DurationUnit.days => _maxCustomDays,
  };

  Duration? _selectedDuration() {
    return switch (_choice) {
      _RenewChoice.h1 => const Duration(hours: 1),
      _RenewChoice.h24 => const Duration(hours: 24),
      _RenewChoice.d7 => const Duration(days: 7),
      _RenewChoice.custom => () {
        final amount = int.tryParse(_amountController.text.trim());
        if (amount == null || amount < 1 || amount > _maxForUnit) return null;
        return switch (_unit) {
          _DurationUnit.minutes => Duration(minutes: amount),
          _DurationUnit.hours => Duration(hours: amount),
          _DurationUnit.days => Duration(days: amount),
        };
      }(),
    };
  }

  String? _validateAmount(String? value, AppLocalizations l10n) {
    final amount = int.tryParse((value ?? '').trim());
    if (amount == null || amount < 1 || amount > _maxForUnit) {
      return l10n.validationRange(
        l10n.credentialRenewCustomAmount,
        '1',
        '$_maxForUnit',
      );
    }
    return null;
  }

  void _confirm() {
    if (_choice == _RenewChoice.custom &&
        !(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final duration = _selectedDuration();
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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (choice, label) in [
                    (_RenewChoice.h1, l10n.credentialRenewPreset1h),
                    (_RenewChoice.h24, l10n.credentialRenewPreset24h),
                    (_RenewChoice.d7, l10n.credentialRenewPreset7d),
                    (_RenewChoice.custom, l10n.credentialRenewCustom),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _choice == choice,
                      onSelected: (_) => setState(() => _choice = choice),
                    ),
                ],
              ),
              if (_choice == _RenewChoice.custom)
                Form(
                  key: _formKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      TextFormField(
                        controller: _amountController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: l10n.credentialRenewCustomAmount,
                          border: const OutlineInputBorder(),
                        ),
                        validator: (value) => _validateAmount(value, l10n),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final (unit, label) in [
                            (
                              _DurationUnit.minutes,
                              l10n.credentialRenewUnitMinutes,
                            ),
                            (
                              _DurationUnit.hours,
                              l10n.credentialRenewUnitHours,
                            ),
                            (_DurationUnit.days, l10n.credentialRenewUnitDays),
                          ])
                            ChoiceChip(
                              label: Text(label),
                              selected: _unit == unit,
                              onSelected: (_) {
                                setState(() => _unit = unit);
                                _formKey.currentState?.validate();
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: _confirm,
          child: Text(l10n.credentialRenewConfirm),
        ),
      ],
    );
  }
}
