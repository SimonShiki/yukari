import 'package:material_ui/material_ui.dart';
import 'package:yukari_core/models/acl.dart';

import '../../../l10n/l10n.dart';
import '../../../utils/acl_groups.dart';
import '../../../utils/validator.dart';
import '../../../widgets/acl_group_picker/acl_group_picker.dart';
import '../../../widgets/dialog/confirm_dialog.dart';
import '../../../widgets/form_section/form_segments.dart';
import '../../share/widgets/share_choice_group.dart';
import 'acl_rule_summary.dart';

/// Prompts to create or edit an [AclRule] with common fields upfront and
/// advanced fields collapsed.
Future<AclRule?> showAclRuleDialog(
  BuildContext context, {
  AclRule? rule,
  required int defaultPriority,
  List<String> declaredGroups = const [],
}) => showDialog<AclRule>(
  context: context,
  useRootNavigator: false,
  builder: (context) => _AclRuleDialog(
    rule: rule,
    defaultPriority: defaultPriority,
    declaredGroups: declaredGroups,
  ),
);

class _AclRuleDialog extends StatefulWidget {
  const _AclRuleDialog({
    this.rule,
    required this.defaultPriority,
    required this.declaredGroups,
  });

  final AclRule? rule;
  final int defaultPriority;
  final List<String> declaredGroups;

  @override
  State<_AclRuleDialog> createState() => _AclRuleDialogState();
}

class _AclRuleDialogState extends State<_AclRuleDialog> {
  final _formKey = GlobalKey<FormState>();

  static const _actions = [AclAction.allow, AclAction.drop, AclAction.noop];
  static const _protocols = [
    AclProtocol.any,
    AclProtocol.tcp,
    AclProtocol.udp,
    AclProtocol.icmp,
    AclProtocol.icmpv6,
    AclProtocol.unspecified,
  ];

  late AclAction _action = widget.rule?.action ?? AclAction.allow;
  late AclProtocol _protocol = widget.rule?.protocol ?? AclProtocol.any;
  late bool _stateful = widget.rule?.stateful ?? true;
  late bool _statefulTouched = widget.rule != null;
  late bool _showMore = false;

  late final _srcGroups = TextEditingController(
    text: (widget.rule?.sourceGroups ?? const []).join('\n'),
  );
  late final _srcIps = TextEditingController(
    text: (widget.rule?.sourceIps ?? const []).join('\n'),
  );
  late final _dstGroups = TextEditingController(
    text: (widget.rule?.destinationGroups ?? const []).join('\n'),
  );
  late final _dstIps = TextEditingController(
    text: (widget.rule?.destinationIps ?? const []).join('\n'),
  );
  late final _dstPorts = TextEditingController(
    text: (widget.rule?.ports ?? const []).join(', '),
  );
  late final _name = TextEditingController(text: widget.rule?.name ?? '');
  late final _description = TextEditingController(
    text: widget.rule?.description ?? '',
  );
  late final _priority = TextEditingController(
    text: '${widget.rule?.priority ?? widget.defaultPriority}',
  );
  late final _srcPorts = TextEditingController(
    text: (widget.rule?.sourcePorts ?? const []).join(', '),
  );
  late final _rateLimit = TextEditingController(
    text: widget.rule != null && widget.rule!.rateLimit > 0
        ? '${widget.rule!.rateLimit}'
        : '',
  );
  late final _burstLimit = TextEditingController(
    text: widget.rule != null && widget.rule!.burstLimit > 0
        ? '${widget.rule!.burstLimit}'
        : '',
  );

  @override
  void dispose() {
    for (final c in [
      _srcGroups,
      _srcIps,
      _dstGroups,
      _dstIps,
      _dstPorts,
      _name,
      _description,
      _priority,
      _srcPorts,
      _rateLimit,
      _burstLimit,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _validatePorts(String? raw) {
    final tokens = parsePortTokens(raw ?? '');
    for (final token in tokens) {
      if (validatePortRange(token) case final error?) return error;
    }
    return null;
  }

  int _parseOptionalUint(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return 0;
    return int.tryParse(trimmed) ?? 0;
  }

  bool _hasAdvancedValidationError() {
    final l10n = context.l10n;
    if (validateIntRange(_priority.text, l10n.aclRulePriority, 0, 65535) !=
        null) {
      return true;
    }
    if (_validatePorts(_srcPorts.text) != null) return true;
    if (validateOptionalIntRange(
          _rateLimit.text,
          l10n.aclRuleRateLimit,
          0,
          0xffffffff,
        ) !=
        null) {
      return true;
    }
    if (validateOptionalIntRange(
          _burstLimit.text,
          l10n.aclRuleBurstLimit,
          0,
          0xffffffff,
        ) !=
        null) {
      return true;
    }
    final rate = _parseOptionalUint(_rateLimit.text);
    final burst = _parseOptionalUint(_burstLimit.text);
    return rate > 0 && burst < 1;
  }

  void _save() {
    if (_hasAdvancedValidationError() && !_showMore) {
      setState(() => _showMore = true);
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      AclRule(
        name: _name.text.trim(),
        description: _description.text.trim(),
        priority: int.parse(_priority.text.trim()),
        enabled: widget.rule?.enabled ?? true,
        protocol: _protocol,
        ports: parsePortTokens(_dstPorts.text),
        sourceIps: parseAclTokens(_srcIps.text),
        destinationIps: parseAclTokens(_dstIps.text),
        sourcePorts: parsePortTokens(_srcPorts.text),
        action: _action,
        rateLimit: _parseOptionalUint(_rateLimit.text),
        burstLimit: _parseOptionalUint(_burstLimit.text),
        stateful: _stateful,
        sourceGroups: parseAclTokens(_srcGroups.text),
        destinationGroups: parseAclTokens(_dstGroups.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AlertDialog(
      title: Text(widget.rule == null ? l10n.aclAddRule : l10n.aclEditRule),
      content: SizedBox(
        width: dialogContentWidth(context),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Text(l10n.aclRuleAction, style: theme.textTheme.labelLarge),
                    ShareChoiceGroup(
                      labels: [
                        for (final action in _actions)
                          aclActionLabel(action, l10n),
                      ],
                      selectedIndex: _actions.indexOf(_action),
                      semanticLabel: l10n.aclRuleAction,
                      onSelected: (index) => setState(() {
                        _action = _actions[index];
                        if (!_statefulTouched) {
                          _stateful = _action == AclAction.allow;
                        }
                      }),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Text(
                      l10n.aclRuleProtocol,
                      style: theme.textTheme.labelLarge,
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final protocol in _protocols)
                          ChoiceChip(
                            label: Text(aclProtocolLabel(protocol, l10n)),
                            selected: _protocol == protocol,
                            onSelected: (_) =>
                                setState(() => _protocol = protocol),
                          ),
                      ],
                    ),
                  ],
                ),
                Text(l10n.aclRuleSource, style: theme.textTheme.titleSmall),
                AclGroupPicker(
                  controller: _srcGroups,
                  label: l10n.aclRuleSourceGroups,
                  suggestedGroups: widget.declaredGroups,
                  maxLines: 2,
                ),
                TextFormField(
                  controller: _srcIps,
                  maxLines: 2,
                  minLines: 1,
                  decoration: InputDecoration(
                    labelText: l10n.aclRuleSourceIps,
                    hintText: '10.0.0.0/24',
                    helperText: l10n.aclRuleIpsHelper,
                    border: const OutlineInputBorder(),
                  ),
                  validator: (value) =>
                      validateLines(value ?? '', validateIpOrCidr),
                ),
                Text(l10n.aclRuleDestination, style: theme.textTheme.titleSmall),
                AclGroupPicker(
                  controller: _dstGroups,
                  label: l10n.aclRuleDestinationGroups,
                  suggestedGroups: widget.declaredGroups,
                  maxLines: 2,
                ),
                TextFormField(
                  controller: _dstIps,
                  maxLines: 2,
                  minLines: 1,
                  decoration: InputDecoration(
                    labelText: l10n.aclRuleDestinationIps,
                    hintText: '192.168.1.0/24',
                    helperText: l10n.aclRuleIpsHelper,
                    border: const OutlineInputBorder(),
                  ),
                  validator: (value) =>
                      validateLines(value ?? '', validateIpOrCidr),
                ),
                TextFormField(
                  controller: _dstPorts,
                  decoration: InputDecoration(
                    labelText: l10n.aclRuleDestinationPorts,
                    hintText: '80, 443, 8000-8100',
                    helperText: l10n.aclRulePortsHelper,
                    border: const OutlineInputBorder(),
                  ),
                  validator: _validatePorts,
                ),
                FormSegments(
                  children: [
                    SwitchSegment(
                      icon: Icons.sync_alt_rounded,
                      title: l10n.aclRuleStateful,
                      subtitle: l10n.aclRuleStatefulSubtitle,
                      value: _stateful,
                      onChanged: (value) => setState(() {
                        _stateful = value;
                        _statefulTouched = true;
                      }),
                    ),
                  ],
                ),
                InkWell(
                  borderRadius: const BorderRadius.all(Radius.circular(12)),
                  onTap: () => setState(() => _showMore = !_showMore),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.aclRuleMoreOptions,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: colors.primary,
                            ),
                          ),
                        ),
                        AnimatedRotation(
                          turns: _showMore ? 0.5 : 0,
                          duration: Durations.short4,
                          child: Icon(
                            Icons.expand_more_rounded,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: Durations.medium2,
                  curve: Easing.emphasizedDecelerate,
                  alignment: Alignment.topCenter,
                  child: Visibility(
                    visible: _showMore,
                    maintainState: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        TextFormField(
                          controller: _name,
                          decoration: InputDecoration(
                            labelText: l10n.aclRuleName,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        TextFormField(
                          controller: _description,
                          maxLines: 2,
                          minLines: 1,
                          decoration: InputDecoration(
                            labelText: l10n.aclRuleDescription,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        TextFormField(
                          controller: _priority,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: l10n.aclRulePriority,
                            helperText: l10n.aclRulePriorityHelper,
                            border: const OutlineInputBorder(),
                          ),
                          validator: (value) => validateIntRange(
                            value ?? '',
                            l10n.aclRulePriority,
                            0,
                            65535,
                          ),
                        ),
                        TextFormField(
                          controller: _srcPorts,
                          decoration: InputDecoration(
                            labelText: l10n.aclRuleSourcePorts,
                            hintText: '1024-65535',
                            helperText: l10n.aclRulePortsHelper,
                            border: const OutlineInputBorder(),
                          ),
                          validator: _validatePorts,
                        ),
                        TextFormField(
                          controller: _rateLimit,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: l10n.aclRuleRateLimit,
                            hintText: '0',
                            helperText: l10n.aclRuleRateLimitHelper,
                            border: const OutlineInputBorder(),
                          ),
                          validator: (value) => validateOptionalIntRange(
                            value ?? '',
                            l10n.aclRuleRateLimit,
                            0,
                            0xffffffff,
                          ),
                        ),
                        TextFormField(
                          controller: _burstLimit,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: l10n.aclRuleBurstLimit,
                            hintText: '0',
                            helperText: l10n.aclRuleBurstLimitHelper,
                            border: const OutlineInputBorder(),
                          ),
                          validator: (value) {
                            final range = validateOptionalIntRange(
                              value ?? '',
                              l10n.aclRuleBurstLimit,
                              0,
                              0xffffffff,
                            );
                            if (range != null) return range;
                            final rate = _parseOptionalUint(_rateLimit.text);
                            final burst = _parseOptionalUint(value ?? '');
                            if (rate > 0 && burst < 1) {
                              return l10n.aclRuleBurstRequired;
                            }
                            return null;
                          },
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
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(onPressed: _save, child: Text(l10n.commonSave)),
      ],
    );
  }
}
