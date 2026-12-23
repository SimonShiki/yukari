import 'dart:async';

import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../controllers/share/qr_share_send_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../utils/validator.dart';
import '../../../widgets/acl_group_picker/acl_group_picker.dart';
import '../../../widgets/duration_picker/lease_duration_picker.dart';
import '../../../widgets/form_section/form_segments.dart';
import 'share_guest_status.dart';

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

  QrShareSendController get _controller => widget.controller;

  @override
  void dispose() {
    _idController.dispose();
    _cidrsController.dispose();
    _groupsController.dispose();
    super.dispose();
  }

  void _regenerateId() {
    _controller.regenerateGuestCredentialId();
    _idController.text = _controller.guestCredentialId.peek();
    _formKey.currentState?.validate();
  }

  void _issue() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    unawaited(_controller.issueGuestCredential());
  }

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      if (!_controller.secureModeEnabled.value) {
        return ShareGuestSecureModeGate(controller: _controller);
      }
      if (_controller.issuedCredential.value case final cred?) {
        return ShareGuestIssuedSummary(
          controller: _controller,
          credential: cred,
        );
      }
      return _draftForm(context);
    },
  );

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
            LeaseDurationPicker(
              title: l10n.shareGuestDuration,
              label1h: l10n.shareGuestDuration1h,
              label24h: l10n.shareGuestDuration24h,
              label7d: l10n.shareGuestDuration7d,
              initialDuration: _controller.guestDuration.peek(),
              onChanged: (duration) {
                if (duration != null) _controller.setGuestDuration(duration);
              },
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
                      ? const M3ELoadingIndicator(
                          constraints: BoxConstraints.tightFor(
                            width: 18,
                            height: 18,
                          ),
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
