import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yukari_core/models/acl.dart';

import '../../../l10n/l10n.dart';
import '../../../widgets/dialog/confirm_dialog.dart';
import '../../../widgets/form_section/form_segments.dart';
import '../../../widgets/choice_group/choice_group.dart';
import 'acl_rule_summary.dart';

/// Prompts to create or edit an [AclChain].
Future<AclChain?> showAclChainDialog(BuildContext context, {AclChain? chain}) =>
    showDialog<AclChain>(
      context: context,
      useRootNavigator: false,
      builder: (context) => _AclChainDialog(chain: chain),
    );

class _AclChainDialog extends StatefulWidget {
  const _AclChainDialog({this.chain});

  final AclChain? chain;

  @override
  State<_AclChainDialog> createState() => _AclChainDialogState();
}

class _AclChainDialogState extends State<_AclChainDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.chain?.name ?? '');
  late final _description = TextEditingController(
    text: widget.chain?.description ?? '',
  );
  late AclChainType _chainType =
      widget.chain?.chainType ?? AclChainType.inbound;
  late AclAction _defaultAction = widget.chain?.defaultAction ?? AclAction.drop;
  late bool _enabled = widget.chain?.enabled ?? true;

  static const _actions = [AclAction.allow, AclAction.drop, AclAction.noop];

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final existing = widget.chain;
    Navigator.of(context).pop(
      AclChain(
        name: _name.text.trim(),
        chainType: _chainType,
        description: _description.text.trim(),
        enabled: _enabled,
        defaultAction: _defaultAction,
        rules: existing?.rules ?? const [],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.chain == null ? l10n.aclAddChain : l10n.aclEditChain),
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
                    labelText: l10n.aclChainName,
                    hintText: 'inbound_policy',
                    border: const OutlineInputBorder(),
                  ),
                  textInputAction: TextInputAction.next,
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? l10n.aclChainNameEmpty
                      : null,
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Text(
                      l10n.aclChainDirection,
                      style: theme.textTheme.labelLarge,
                    ),
                    ChoiceGroup(
                      labels: [
                        for (final type in AclChainType.values)
                          aclChainTypeLabel(type, l10n),
                      ],
                      selectedIndex: AclChainType.values.indexOf(_chainType),
                      semanticLabel: l10n.aclChainDirection,
                      onSelected: (index) => setState(
                        () => _chainType = AclChainType.values[index],
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Text(
                      l10n.aclChainDefaultAction,
                      style: theme.textTheme.labelLarge,
                    ),
                    ChoiceGroup(
                      labels: [
                        for (final action in _actions)
                          aclActionLabel(action, l10n),
                      ],
                      selectedIndex: _actions.indexOf(_defaultAction),
                      semanticLabel: l10n.aclChainDefaultAction,
                      onSelected: (index) =>
                          setState(() => _defaultAction = _actions[index]),
                    ),
                  ],
                ),
                TextFormField(
                  controller: _description,
                  maxLines: 2,
                  minLines: 1,
                  decoration: InputDecoration(
                    labelText: l10n.aclChainDescription,
                    border: const OutlineInputBorder(),
                  ),
                ),
                FormSegments(
                  children: [
                    SwitchSegment(
                      icon: Icons.power_settings_new_rounded,
                      title: l10n.aclChainEnabled,
                      subtitle: l10n.aclChainEnabledSubtitle,
                      value: _enabled,
                      onChanged: (value) => setState(() => _enabled = value),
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
