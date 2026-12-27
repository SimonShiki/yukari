import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yukari_core/models/network_components.dart';

import '../../../../l10n/l10n.dart';
import '../../../../utils/acl_groups.dart';
import '../../../../utils/validator.dart';
import '../../../../widgets/acl_group_picker/acl_group_picker.dart';
import '../../../../widgets/dialog/confirm_dialog.dart';
import '../../../../widgets/form_section/form_segments.dart';

/// Prompts to edit a managed credential's permission fields.
Future<ManagedCredential?> showCredentialEditDialog(
  BuildContext context, {
  required ManagedCredential credential,
  List<String> suggestedGroups = const [],
}) => showDialog<ManagedCredential>(
  context: context,
  useRootNavigator: false,
  builder: (context) => _CredentialEditDialog(
    credential: credential,
    suggestedGroups: suggestedGroups,
  ),
);

class _CredentialEditDialog extends StatefulWidget {
  const _CredentialEditDialog({
    required this.credential,
    required this.suggestedGroups,
  });

  final ManagedCredential credential;
  final List<String> suggestedGroups;

  @override
  State<_CredentialEditDialog> createState() => _CredentialEditDialogState();
}

class _CredentialEditDialogState extends State<_CredentialEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _groups = TextEditingController(
    text: widget.credential.groups.join('\n'),
  );
  late final _cidrs = TextEditingController(
    text: widget.credential.allowedProxyCidrs.join('\n'),
  );
  late bool _allowRelay = widget.credential.allowRelay;
  late bool _reusable = widget.credential.reusable;

  @override
  void dispose() {
    _groups.dispose();
    _cidrs.dispose();
    super.dispose();
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      widget.credential.copyWith(
        groups: parseAclTokens(_groups.text),
        allowedProxyCidrs: parseAclTokens(_cidrs.text),
        allowRelay: _allowRelay,
        reusable: _reusable,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      icon: const Icon(Icons.tune_rounded),
      title: Text(l10n.credentialEditTitle(widget.credential.id)),
      content: SizedBox(
        width: dialogContentWidth(context),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                AclGroupPicker(
                  controller: _groups,
                  suggestedGroups: widget.suggestedGroups,
                  label: l10n.credentialGroups,
                  helper: l10n.networkOnePerLine(l10n.credentialGroupsHelper),
                ),
                TextFormField(
                  controller: _cidrs,
                  maxLines: 3,
                  minLines: 1,
                  decoration: InputDecoration(
                    labelText: l10n.credentialAllowedProxyCidrs,
                    hintText: '192.168.1.0/24',
                    helperText: l10n.networkOnePerLine(
                      l10n.credentialAllowedProxyCidrsHelper,
                    ),
                    border: const OutlineInputBorder(),
                  ),
                  validator: (value) =>
                      validateLines(value ?? '', validateAnyCidr),
                ),
                FormSegments(
                  children: [
                    SwitchSegment(
                      icon: Icons.alt_route_rounded,
                      title: l10n.credentialAllowRelay,
                      subtitle: l10n.credentialAllowRelaySubtitle,
                      value: _allowRelay,
                      onChanged: (value) => setState(() => _allowRelay = value),
                    ),
                    SwitchSegment(
                      icon: Icons.repeat_rounded,
                      title: l10n.credentialReusable,
                      subtitle: l10n.credentialReusableSubtitle,
                      value: _reusable,
                      onChanged: (value) => setState(() => _reusable = value),
                    ),
                  ],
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
          onPressed: _save,
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
