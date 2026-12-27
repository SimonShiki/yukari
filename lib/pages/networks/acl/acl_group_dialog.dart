import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yukari_core/models/acl.dart';

import '../../../l10n/l10n.dart';
import '../../../widgets/dialog/confirm_dialog.dart';

/// Prompts to add or edit an [AclGroupIdentity].
Future<AclGroupIdentity?> showAclGroupDialog(
  BuildContext context, {
  AclGroupIdentity? group,
  required List<String> existingNames,
  required String Function() onGenerateSecret,
}) => showDialog<AclGroupIdentity>(
  context: context,
  useRootNavigator: false,
  builder: (context) => _AclGroupDialog(
    group: group,
    existingNames: existingNames,
    onGenerateSecret: onGenerateSecret,
  ),
);

class _AclGroupDialog extends StatefulWidget {
  const _AclGroupDialog({
    this.group,
    required this.existingNames,
    required this.onGenerateSecret,
  });

  final AclGroupIdentity? group;
  final List<String> existingNames;
  final String Function() onGenerateSecret;

  @override
  State<_AclGroupDialog> createState() => _AclGroupDialogState();
}

class _AclGroupDialogState extends State<_AclGroupDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.group?.groupName ?? '');
  late final _secret = TextEditingController(
    text: widget.group?.groupSecret ?? '',
  );
  bool _obscure = true;

  @override
  void dispose() {
    _name.dispose();
    _secret.dispose();
    super.dispose();
  }

  void _generate() {
    _secret.text = widget.onGenerateSecret();
    setState(() => _obscure = false);
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      AclGroupIdentity(groupName: _name.text.trim(), groupSecret: _secret.text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(widget.group == null ? l10n.aclAddGroup : l10n.aclEditGroup),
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
                TextFormField(
                  controller: _name,
                  decoration: InputDecoration(
                    labelText: l10n.aclGroupName,
                    hintText: 'guest',
                    border: const OutlineInputBorder(),
                  ),
                  textInputAction: TextInputAction.next,
                  validator: (value) {
                    final trimmed = (value ?? '').trim();
                    if (trimmed.isEmpty) return l10n.aclGroupNameEmpty;
                    if (widget.existingNames.contains(trimmed)) {
                      return l10n.aclGroupNameDuplicate(trimmed);
                    }
                    return null;
                  },
                ),
                TextFormField(
                  controller: _secret,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    labelText: l10n.aclGroupSecret,
                    helperText: l10n.aclGroupSecretHelper,
                    border: const OutlineInputBorder(),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: _obscure
                              ? l10n.networkShowSecret
                              : l10n.networkHideSecret,
                          onPressed: () => setState(() => _obscure = !_obscure),
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.aclGroupSecretGenerate,
                          onPressed: _generate,
                          icon: const Icon(Icons.auto_awesome_rounded),
                        ),
                      ],
                    ),
                  ),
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
