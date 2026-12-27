import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yukari_core/models/network_components.dart';

import '../../../l10n/l10n.dart';
import '../../../utils/acl_groups.dart';
import '../../../utils/validator.dart';
import '../../../widgets/acl_group_picker/acl_group_picker.dart';
import '../../../widgets/dialog/confirm_dialog.dart';

/// Prompts to add or edit a [VpnPortalClient] with optional ACL group chips.
Future<VpnPortalClient?> showVpnPortalClientDialog(
  BuildContext context, {
  VpnPortalClient? client,
  List<String> suggestedGroups = const [],
}) => showDialog<VpnPortalClient>(
  context: context,
  useRootNavigator: false,
  builder: (context) =>
      _VpnPortalClientDialog(client: client, suggestedGroups: suggestedGroups),
);

class _VpnPortalClientDialog extends StatefulWidget {
  const _VpnPortalClientDialog({this.client, required this.suggestedGroups});

  final VpnPortalClient? client;
  final List<String> suggestedGroups;

  @override
  State<_VpnPortalClientDialog> createState() => _VpnPortalClientDialogState();
}

class _VpnPortalClientDialogState extends State<_VpnPortalClientDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.client?.name ?? '');
  late final _virtualIp = TextEditingController(
    text: widget.client?.virtualIp ?? '',
  );
  late final _groups = TextEditingController(
    text: (widget.client?.groups ?? const []).join('\n'),
  );

  @override
  void dispose() {
    _name.dispose();
    _virtualIp.dispose();
    _groups.dispose();
    super.dispose();
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      VpnPortalClient(
        name: _name.text.trim(),
        virtualIp: _virtualIp.text.trim(),
        groups: parseAclTokens(_groups.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(
        widget.client == null
            ? l10n.advancedVpnPortalAddClient
            : l10n.advancedVpnPortalEditClient,
      ),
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
                    labelText: l10n.advancedVpnPortalClientName,
                    hintText: 'phone',
                    border: const OutlineInputBorder(),
                  ),
                  textInputAction: TextInputAction.next,
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? l10n.advancedVpnPortalClientNameEmpty
                      : null,
                ),
                TextFormField(
                  controller: _virtualIp,
                  decoration: InputDecoration(
                    labelText: l10n.advancedVpnPortalClientVirtualIp,
                    hintText: '10.14.14.2/24',
                    helperText: l10n.advancedVpnPortalClientVirtualIpHelper,
                    border: const OutlineInputBorder(),
                  ),
                  textInputAction: TextInputAction.next,
                  validator: (value) => validateIpOrCidr(value ?? ''),
                ),
                AclGroupPicker(
                  controller: _groups,
                  suggestedGroups: widget.suggestedGroups,
                  label: l10n.advancedVpnPortalClientGroups,
                  helper: l10n.networkOnePerLine(
                    l10n.advancedVpnPortalClientGroupsHelper,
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
