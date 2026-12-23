import 'package:material_ui/material_ui.dart';
import 'package:yukari_core/models/acl.dart';

import '../../../l10n/l10n.dart';
import '../../../utils/validator.dart';
import '../../../widgets/acl_group_picker/acl_group_picker.dart';
import '../../../widgets/choice_group/choice_group.dart';
import '../../../widgets/form_section/form_segments.dart';
import 'acl_rule_summary.dart';

/// Primary match conditions section of the ACL rule dialog.
class AclRuleBasicFields extends StatelessWidget {
  const AclRuleBasicFields({
    super.key,
    required this.action,
    required this.protocol,
    required this.stateful,
    required this.declaredGroups,
    required this.srcGroupsController,
    required this.srcIpsController,
    required this.dstGroupsController,
    required this.dstIpsController,
    required this.dstPortsController,
    required this.onActionChanged,
    required this.onProtocolChanged,
    required this.onStatefulChanged,
    required this.validatePorts,
  });

  static const actions = [AclAction.allow, AclAction.drop, AclAction.noop];
  static const protocols = [
    AclProtocol.any,
    AclProtocol.tcp,
    AclProtocol.udp,
    AclProtocol.icmp,
    AclProtocol.icmpv6,
    AclProtocol.unspecified,
  ];

  final AclAction action;
  final AclProtocol protocol;
  final bool stateful;
  final List<String> declaredGroups;
  final TextEditingController srcGroupsController;
  final TextEditingController srcIpsController;
  final TextEditingController dstGroupsController;
  final TextEditingController dstIpsController;
  final TextEditingController dstPortsController;
  final ValueChanged<AclAction> onActionChanged;
  final ValueChanged<AclProtocol> onProtocolChanged;
  final ValueChanged<bool> onStatefulChanged;
  final FormFieldValidator<String> validatePorts;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(l10n.aclRuleAction, style: theme.textTheme.labelLarge),
            ChoiceGroup(
              labels: [
                for (final item in actions) aclActionLabel(item, l10n),
              ],
              selectedIndex: actions.indexOf(action),
              semanticLabel: l10n.aclRuleAction,
              onSelected: (index) => onActionChanged(actions[index]),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(l10n.aclRuleProtocol, style: theme.textTheme.labelLarge),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final item in protocols)
                  ChoiceChip(
                    label: Text(aclProtocolLabel(item, l10n)),
                    selected: protocol == item,
                    onSelected: (_) => onProtocolChanged(item),
                  ),
              ],
            ),
          ],
        ),
        Text(l10n.aclRuleSource, style: theme.textTheme.titleSmall),
        AclGroupPicker(
          controller: srcGroupsController,
          label: l10n.aclRuleSourceGroups,
          suggestedGroups: declaredGroups,
          maxLines: 2,
        ),
        TextFormField(
          controller: srcIpsController,
          maxLines: 2,
          minLines: 1,
          decoration: InputDecoration(
            labelText: l10n.aclRuleSourceIps,
            hintText: '10.0.0.0/24',
            helperText: l10n.aclRuleIpsHelper,
            border: const OutlineInputBorder(),
          ),
          validator: (value) => validateLines(value ?? '', validateIpOrCidr),
        ),
        Text(l10n.aclRuleDestination, style: theme.textTheme.titleSmall),
        AclGroupPicker(
          controller: dstGroupsController,
          label: l10n.aclRuleDestinationGroups,
          suggestedGroups: declaredGroups,
          maxLines: 2,
        ),
        TextFormField(
          controller: dstIpsController,
          maxLines: 2,
          minLines: 1,
          decoration: InputDecoration(
            labelText: l10n.aclRuleDestinationIps,
            hintText: '192.168.1.0/24',
            helperText: l10n.aclRuleIpsHelper,
            border: const OutlineInputBorder(),
          ),
          validator: (value) => validateLines(value ?? '', validateIpOrCidr),
        ),
        TextFormField(
          controller: dstPortsController,
          decoration: InputDecoration(
            labelText: l10n.aclRuleDestinationPorts,
            hintText: '80, 443, 8000-8100',
            helperText: l10n.aclRulePortsHelper,
            border: const OutlineInputBorder(),
          ),
          validator: validatePorts,
        ),
        FormSegments(
          children: [
            SwitchSegment(
              icon: Icons.sync_alt_rounded,
              title: l10n.aclRuleStateful,
              subtitle: l10n.aclRuleStatefulSubtitle,
              value: stateful,
              onChanged: onStatefulChanged,
            ),
          ],
        ),
      ],
    );
  }
}
