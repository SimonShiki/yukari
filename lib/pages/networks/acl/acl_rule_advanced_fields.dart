import 'package:material_ui/material_ui.dart';

import '../../../l10n/l10n.dart';
import '../../../utils/validator.dart';

/// Collapsible advanced options section of the ACL rule dialog.
class AclRuleAdvancedFields extends StatelessWidget {
  const AclRuleAdvancedFields({
    super.key,
    required this.expanded,
    required this.onToggle,
    required this.nameController,
    required this.descriptionController,
    required this.priorityController,
    required this.srcPortsController,
    required this.rateLimitController,
    required this.burstLimitController,
    required this.validatePorts,
    required this.validateBurstLimit,
  });

  final bool expanded;
  final VoidCallback onToggle;
  final TextEditingController nameController;
  final TextEditingController descriptionController;
  final TextEditingController priorityController;
  final TextEditingController srcPortsController;
  final TextEditingController rateLimitController;
  final TextEditingController burstLimitController;
  final FormFieldValidator<String> validatePorts;
  final FormFieldValidator<String> validateBurstLimit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        InkWell(
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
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
                  turns: expanded ? 0.5 : 0,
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
            visible: expanded,
            maintainState: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: l10n.aclRuleName,
                    border: const OutlineInputBorder(),
                  ),
                ),
                TextFormField(
                  controller: descriptionController,
                  maxLines: 2,
                  minLines: 1,
                  decoration: InputDecoration(
                    labelText: l10n.aclRuleDescription,
                    border: const OutlineInputBorder(),
                  ),
                ),
                TextFormField(
                  controller: priorityController,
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
                  controller: srcPortsController,
                  decoration: InputDecoration(
                    labelText: l10n.aclRuleSourcePorts,
                    hintText: '1024-65535',
                    helperText: l10n.aclRulePortsHelper,
                    border: const OutlineInputBorder(),
                  ),
                  validator: validatePorts,
                ),
                TextFormField(
                  controller: rateLimitController,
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
                  controller: burstLimitController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: l10n.aclRuleBurstLimit,
                    hintText: '0',
                    helperText: l10n.aclRuleBurstLimitHelper,
                    border: const OutlineInputBorder(),
                  ),
                  validator: validateBurstLimit,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
