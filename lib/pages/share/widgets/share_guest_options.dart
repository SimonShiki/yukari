import 'dart:async';

import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/network_components.dart';

import '../../../controllers/share/qr_share_send_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../utils/credential_format.dart';
import '../../../utils/validator.dart';
import '../../../widgets/acl_group_picker/acl_group_picker.dart';
import '../../../widgets/form_section/form_segments.dart';

enum _GuestDurationPreset { h1, h24, d7, custom }

enum _DurationUnit { minutes, hours, days }

const _maxCustomDays = 3650;

/// Guest credential configuration, secure-mode gate, and issuance summary.
class ShareGuestOptions extends StatefulWidget {
  const ShareGuestOptions({super.key, required this.controller});

  final QrShareSendController controller;

  @override
  State<ShareGuestOptions> createState() => _ShareGuestOptionsState();
}

class _ShareGuestOptionsState extends State<ShareGuestOptions> {
  final _formKey = GlobalKey<FormState>();
  late final _idController = TextEditingController(
    text: widget.controller.guestCredentialId.peek(),
  );
  late final _cidrsController = TextEditingController(
    text: widget.controller.guestAllowedProxyCidrsText.peek(),
  );
  late final _groupsController = TextEditingController(
    text: widget.controller.guestGroupsText.peek(),
  );
  final _customAmountController = TextEditingController(text: '12');
  _GuestDurationPreset _preset = _GuestDurationPreset.h24;
  _DurationUnit _unit = _DurationUnit.hours;

  QrShareSendController get _controller => widget.controller;

  @override
  void dispose() {
    _idController.dispose();
    _cidrsController.dispose();
    _groupsController.dispose();
    _customAmountController.dispose();
    super.dispose();
  }

  int get _maxForUnit => switch (_unit) {
    _DurationUnit.minutes => _maxCustomDays * 24 * 60,
    _DurationUnit.hours => _maxCustomDays * 24,
    _DurationUnit.days => _maxCustomDays,
  };

  void _selectPreset(_GuestDurationPreset preset) {
    setState(() => _preset = preset);
    switch (preset) {
      case _GuestDurationPreset.h1:
        _controller.setGuestDuration(const Duration(hours: 1));
      case _GuestDurationPreset.h24:
        _controller.setGuestDuration(const Duration(hours: 24));
      case _GuestDurationPreset.d7:
        _controller.setGuestDuration(const Duration(days: 7));
      case _GuestDurationPreset.custom:
        _syncCustomDuration();
    }
  }

  void _syncCustomDuration() {
    final amount = int.tryParse(_customAmountController.text.trim());
    if (amount == null || amount < 1 || amount > _maxForUnit) return;
    _controller.setGuestDuration(switch (_unit) {
      _DurationUnit.minutes => Duration(minutes: amount),
      _DurationUnit.hours => Duration(hours: amount),
      _DurationUnit.days => Duration(days: amount),
    });
  }

  void _regenerateId() {
    _controller.regenerateGuestCredentialId();
    _idController.text = _controller.guestCredentialId.peek();
    _formKey.currentState?.validate();
  }

  void _issue() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_preset == _GuestDurationPreset.custom) _syncCustomDuration();
    unawaited(_controller.issueGuestCredential());
  }

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      if (!_controller.secureModeEnabled.value) return _secureModeGate(context);
      if (_controller.issuedCredential.value case final cred?) {
        return _issuedSummary(context, cred);
      }
      return _draftForm(context);
    },
  );

  Widget _secureModeGate(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            spacing: 12,
            children: [
              Icon(Icons.security_rounded, color: colors.primary),
              Expanded(
                child: Text(
                  l10n.shareGuestSecureModeRequired,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          SignalBuilder(
            builder: (context) {
              final enabling = _controller.enablingSecureMode.value;
              return M3EButton.icon(
                onPressed: enabling
                    ? null
                    : () => unawaited(_controller.enableSecureMode()),
                icon: enabling
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.shield_outlined),
                label: Text(l10n.shareGuestEnableSecureMode),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _issuedSummary(BuildContext context, ManagedCredential cred) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final expiryText = cred.expiryUnix == 0
        ? l10n.credentialExpiresNever
        : l10n.credentialExpiresAt(
            formatLeaseExpiryTimestamp(
              DateTime.fromMillisecondsSinceEpoch(
                cred.expiryUnix * 1000,
                isUtc: true,
              ),
            ),
          );
    final banner = _controller.isReShowingExistingCredential
        ? l10n.shareGuestExistingBanner(cred.id)
        : l10n.shareGuestIssuedBanner(cred.id);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(Icons.verified_user_rounded, size: 18, color: colors.primary),
              Expanded(
                child: Text(banner, style: Theme.of(context).textTheme.titleSmall),
              ),
            ],
          ),
          Text(
            expiryText,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (cred.groups.isNotEmpty)
            Text(
              l10n.credentialTooltipGroups(cred.groups.join(', ')),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          Text(
            [
              cred.reusable
                  ? l10n.credentialTooltipUsageReusable
                  : l10n.credentialTooltipUsageOneTime,
              cred.allowRelay
                  ? l10n.credentialTooltipRelayAllowed
                  : l10n.credentialTooltipRelayDenied,
            ].join(' · '),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (cred.allowedProxyCidrs.isNotEmpty)
            Text(
              l10n.credentialTooltipProxyCidrs(cred.allowedProxyCidrs.join(', ')),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  Widget _draftForm(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            TextFormField(
              controller: _idController,
              decoration: InputDecoration(
                labelText: l10n.shareGuestCredentialId,
                helperText: l10n.shareGuestCredentialIdHelper,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: l10n.shareGuestRegenerateId,
                  onPressed: _regenerateId,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ),
              onChanged: _controller.setGuestCredentialId,
              validator: (value) =>
                  _controller.validateGuestCredentialId(value ?? ''),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text(
                  l10n.shareGuestDuration,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (preset, label) in [
                      (_GuestDurationPreset.h1, l10n.shareGuestDuration1h),
                      (_GuestDurationPreset.h24, l10n.shareGuestDuration24h),
                      (_GuestDurationPreset.d7, l10n.shareGuestDuration7d),
                      (
                        _GuestDurationPreset.custom,
                        l10n.credentialRenewCustom,
                      ),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: _preset == preset,
                        onSelected: (_) => _selectPreset(preset),
                      ),
                  ],
                ),
                if (_preset == _GuestDurationPreset.custom) ...[
                  TextFormField(
                    controller: _customAmountController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: l10n.credentialRenewCustomAmount,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => _syncCustomDuration(),
                    validator: (value) {
                      final n = int.tryParse((value ?? '').trim());
                      if (n == null || n < 1 || n > _maxForUnit) {
                        return l10n.validationRange(
                          l10n.credentialRenewCustomAmount,
                          '1',
                          '$_maxForUnit',
                        );
                      }
                      return null;
                    },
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
                        (_DurationUnit.hours, l10n.credentialRenewUnitHours),
                        (_DurationUnit.days, l10n.credentialRenewUnitDays),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: _unit == unit,
                          onSelected: (_) {
                            setState(() => _unit = unit);
                            _syncCustomDuration();
                            _formKey.currentState?.validate();
                          },
                        ),
                    ],
                  ),
                ],
              ],
            ),
            FormSegments(
              children: [
                SignalBuilder(
                  builder: (context) => SwitchSegment(
                    icon: Icons.looks_one_outlined,
                    title: l10n.shareGuestOneTime,
                    subtitle: l10n.shareGuestOneTimeSubtitle,
                    value: !_controller.guestReusable.value,
                    onChanged: (oneTime) =>
                        _controller.setGuestReusable(!oneTime),
                  ),
                ),
                SignalBuilder(
                  builder: (context) => SwitchSegment(
                    icon: Icons.alt_route_rounded,
                    title: l10n.credentialAllowRelay,
                    subtitle: l10n.credentialAllowRelaySubtitle,
                    value: _controller.guestAllowRelay.value,
                    onChanged: _controller.setGuestAllowRelay,
                  ),
                ),
              ],
            ),
            TextFormField(
              controller: _cidrsController,
              maxLines: 2,
              minLines: 1,
              decoration: InputDecoration(
                labelText: l10n.credentialAllowedProxyCidrs,
                hintText: '192.168.1.0/24',
                helperText: l10n.networkOnePerLine(
                  l10n.credentialAllowedProxyCidrsHelper,
                ),
                border: const OutlineInputBorder(),
              ),
              onChanged: _controller.setGuestAllowedProxyCidrsText,
              validator: (value) => validateLines(value ?? '', validateAnyCidr),
            ),
            SignalBuilder(
              builder: (context) => AclGroupPicker(
                controller: _groupsController,
                suggestedGroups: _controller.suggestedAclGroups.value,
                label: l10n.credentialGroups,
                helper: l10n.networkOnePerLine(l10n.credentialGroupsHelper),
                maxLines: 2,
                onChanged: _controller.setGuestGroupsText,
              ),
            ),
            SignalBuilder(
              builder: (context) {
                final issuing = _controller.issuingGuest.value;
                final hostBlocked = _controller.guestHostBlocked.value;
                return M3EButton.icon(
                  onPressed: issuing || hostBlocked ? null : _issue,
                  icon: issuing
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.qr_code_2_rounded),
                  label: Text(l10n.shareGuestIssueAndGenerate),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
