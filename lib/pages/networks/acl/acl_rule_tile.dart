import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/acl.dart';
import 'package:yukari_core/models/acl_stats.dart';

import '../../../l10n/l10n.dart';
import '../../../widgets/context_menu/m3e_context_menu.dart';
import '../../../widgets/metadata_chip/metadata_chip.dart';
import '../../../widgets/overflow_text/overflow_text.dart';
import 'acl_rule_hit_badge.dart';
import 'acl_rule_summary.dart';

/// Displays one [AclRule] inside a segmented list item with summary, switch, and menu.
class AclRuleTile extends StatelessWidget {
  const AclRuleTile({
    super.key,
    required this.rule,
    required this.onEdit,
    required this.onDuplicate,
    required this.onDelete,
    required this.onToggleEnabled,
    this.ruleOccurrence = 0,
    this.ruleStats,
  });

  final AclRule rule;
  final int ruleOccurrence;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;
  final ValueChanged<bool> onToggleEnabled;
  final ReadonlySignal<List<AclRuleStat>>? ruleStats;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (actionBg, actionFg) = switch (rule.action) {
      AclAction.allow => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      AclAction.drop => (colors.errorContainer, colors.onErrorContainer),
      AclAction.noop => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
    };
    final metaParts = <String>[
      if (rule.name.trim().isNotEmpty) rule.name.trim(),
      if (rule.description.trim().isNotEmpty) rule.description.trim(),
      l10n.aclSummaryPriority(rule.priority),
    ];

    final ruleLabel = rule.name.isNotEmpty
        ? rule.name
        : formatAclRuleSummary(rule, l10n);
    return M3EContextMenu(
      tooltip: l10n.cardMoreOptions(ruleLabel),
      actions: [
        M3EMenuAction(
          icon: Icons.edit_rounded,
          label: l10n.aclEditRule,
          onPressed: onEdit,
        ),
        M3EMenuAction(
          icon: Icons.copy_rounded,
          label: l10n.aclDuplicateRule,
          onPressed: onDuplicate,
        ),
        M3EMenuAction(
          icon: Icons.delete_outline_rounded,
          label: l10n.aclDeleteRule,
          destructive: true,
          onPressed: onDelete,
        ),
      ],
      builder: (context, menuButton) => Row(
        spacing: 8,
        children: [
          Expanded(
            child: Opacity(
              opacity: rule.enabled ? 1 : 0.6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Badge(
                        backgroundColor: actionBg,
                        textColor: actionFg,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        label: Text(
                          aclActionLabel(rule.action, l10n),
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                      if (rule.protocol != AclProtocol.unspecified)
                        MetadataChip.protocol(
                          aclProtocolLabel(rule.protocol, l10n),
                        ),
                      if (ruleStats case final stats?)
                        AclRuleHitBadge.live(
                          rule: rule,
                          ruleStats: stats,
                          occurrence: ruleOccurrence,
                        ),
                    ],
                  ),
                  Text(
                    formatAclRuleSummary(rule, l10n),
                    style: theme.emphasizedTextTheme.bodyMedium,
                  ),
                  OverflowText(
                    metaParts.join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Semantics(
            label: l10n.aclToggleRule(ruleLabel),
            child: Switch(value: rule.enabled, onChanged: onToggleEnabled),
          ),
          menuButton,
        ],
      ),
    );
  }
}
