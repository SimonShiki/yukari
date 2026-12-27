import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yukari_core/models/acl.dart';

import '../../../l10n/l10n.dart';
import '../../../utils/acl_groups.dart';
import '../../../utils/validator.dart';
import '../../../widgets/dialog/confirm_dialog.dart';
import 'acl_rule_advanced_fields.dart';
import 'acl_rule_basic_fields.dart';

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

  late AclAction _action = widget.rule?.action ?? AclAction.allow;
  late AclProtocol _protocol = widget.rule?.protocol ?? AclProtocol.any;
  late bool _stateful = widget.rule?.stateful ?? true;
  late bool _statefulTouched = widget.rule != null;
  bool _showMore = false;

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
    for (final token in parsePortTokens(raw ?? '')) {
      if (validatePortRange(token) case final error?) return error;
    }
    return null;
  }

  int _parseOptionalUint(String text) {
    final trimmed = text.trim();
    return trimmed.isEmpty ? 0 : (int.tryParse(trimmed) ?? 0);
  }

  String? _validateBurstLimit(String? value) {
    final l10n = context.l10n;
    final range = validateOptionalIntRange(
      value ?? '',
      l10n.aclRuleBurstLimit,
      0,
      0xffffffff,
    );
    if (range != null) return range;
    if (_parseOptionalUint(_rateLimit.text) > 0 &&
        _parseOptionalUint(value ?? '') < 1) {
      return l10n.aclRuleBurstRequired;
    }
    return null;
  }

  bool _hasAdvancedValidationError() {
    final l10n = context.l10n;
    return validateIntRange(_priority.text, l10n.aclRulePriority, 0, 65535) !=
            null ||
        _validatePorts(_srcPorts.text) != null ||
        validateOptionalIntRange(
              _rateLimit.text,
              l10n.aclRuleRateLimit,
              0,
              0xffffffff,
            ) !=
            null ||
        _validateBurstLimit(_burstLimit.text) != null;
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
                AclRuleBasicFields(
                  action: _action,
                  protocol: _protocol,
                  stateful: _stateful,
                  declaredGroups: widget.declaredGroups,
                  srcGroupsController: _srcGroups,
                  srcIpsController: _srcIps,
                  dstGroupsController: _dstGroups,
                  dstIpsController: _dstIps,
                  dstPortsController: _dstPorts,
                  onActionChanged: (action) => setState(() {
                    _action = action;
                    if (!_statefulTouched) {
                      _stateful = _action == AclAction.allow;
                    }
                  }),
                  onProtocolChanged: (protocol) =>
                      setState(() => _protocol = protocol),
                  onStatefulChanged: (value) => setState(() {
                    _stateful = value;
                    _statefulTouched = true;
                  }),
                  validatePorts: _validatePorts,
                ),
                AclRuleAdvancedFields(
                  expanded: _showMore,
                  onToggle: () => setState(() => _showMore = !_showMore),
                  nameController: _name,
                  descriptionController: _description,
                  priorityController: _priority,
                  srcPortsController: _srcPorts,
                  rateLimitController: _rateLimit,
                  burstLimitController: _burstLimit,
                  validatePorts: _validatePorts,
                  validateBurstLimit: _validateBurstLimit,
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
