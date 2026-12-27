import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/acl.dart';
import 'package:yukari_core/models/acl_stats.dart';

import '../../../l10n/l10n.dart';
import '../../../widgets/context_menu/m3e_context_menu.dart';
import '../../../widgets/form_section/form_segments.dart';
import '../../../widgets/list_editor/list_editor_segments.dart';
import '../../../widgets/metadata_chip/metadata_chip.dart';
import '../../../widgets/overflow_text/overflow_text.dart';
import 'acl_rule_summary.dart';
import 'acl_rule_tile.dart';

/// Displays one [AclChain] header on the surface with a reorderable segmented list of [AclRule]s.
class AclChainCard extends StatelessWidget {
  const AclChainCard({
    super.key,
    required this.chainIndex,
    required this.chain,
    required this.ruleKeyBuilder,
    required this.onToggleChainEnabled,
    required this.onEditChain,
    required this.onDeleteChain,
    required this.onAddRule,
    required this.onEditRule,
    required this.onDuplicateRule,
    required this.onDeleteRule,
    required this.onToggleRuleEnabled,
    required this.onReorderRule,
    this.ruleOccurrences = const [],
    this.ruleStats,
  });

  final int chainIndex;
  final AclChain chain;
  final Object Function(int ruleIndex) ruleKeyBuilder;
  final List<int> ruleOccurrences;
  final ValueChanged<bool> onToggleChainEnabled;
  final VoidCallback onEditChain;
  final VoidCallback onDeleteChain;
  final VoidCallback onAddRule;
  final ValueChanged<int> onEditRule;
  final ValueChanged<int> onDuplicateRule;
  final ValueChanged<int> onDeleteRule;
  final void Function(int ruleIndex, bool enabled) onToggleRuleEnabled;
  final void Function(int oldIndex, int newIndex) onReorderRule;
  final ReadonlySignal<List<AclRuleStat>>? ruleStats;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final directionIcon = switch (chain.chainType) {
      AclChainType.inbound => Icons.call_received_rounded,
      AclChainType.outbound => Icons.call_made_rounded,
      AclChainType.forward => Icons.alt_route_rounded,
    };
    final (defaultBg, defaultFg) = switch (chain.defaultAction) {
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        M3EContextMenu(
          tooltip: l10n.cardMoreOptions(chain.name),
          actions: [
            M3EMenuAction(
              icon: Icons.add_rounded,
              label: l10n.aclAddRule,
              onPressed: onAddRule,
            ),
            M3EMenuAction(
              icon: Icons.edit_rounded,
              label: l10n.aclEditChain,
              onPressed: onEditChain,
            ),
            M3EMenuAction(
              icon: Icons.delete_outline_rounded,
              label: l10n.aclDeleteChain,
              destructive: true,
              onPressed: onDeleteChain,
            ),
          ],
          builder: (context, menuButton) => M3EListItem(
            contentPadding: const EdgeInsets.fromLTRB(16, 0, 4, 8),
            leading: M3EContainer(
              Shapes.c9SidedCookie,
              width: 40,
              height: 40,
              color: colors.secondaryContainer,
              child: Icon(
                directionIcon,
                size: 20,
                color: colors.onSecondaryContainer,
              ),
            ),
            headline: OverflowText(
              chain.name,
              style: theme.emphasizedTextTheme.titleMedium,
            ),
            supportingText: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    MetadataChip(aclChainTypeLabel(chain.chainType, l10n)),
                    Badge(
                      backgroundColor: defaultBg,
                      textColor: defaultFg,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      label: Text(
                        aclDefaultActionLabel(chain.defaultAction, l10n),
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                  ],
                ),
                if (chain.description.trim().isNotEmpty)
                  OverflowText(
                    chain.description.trim(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  label: l10n.aclToggleChain(chain.name),
                  child: Switch(
                    value: chain.enabled,
                    onChanged: onToggleChainEnabled,
                  ),
                ),
                menuButton,
              ],
            ),
          ),
        ),
        M3EReorderableSegmentedList.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          listPadding: EdgeInsets.zero,
          buildDefaultDragHandles: true,
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          haptic: M3EHapticFeedback.light,
          itemCount: chain.rules.length,
          keyBuilder: (i) => ValueKey(ruleKeyBuilder(i)),
          onTap: onEditRule,
          onReorder: onReorderRule,
          emptyBuilder: FormSegments(
            children: [
              EmptyListSegment(
                icon: Icons.rule_rounded,
                text: l10n.aclChainNoRules,
              ),
            ],
          ),
          itemBuilder: (context, i) => AclRuleTile(
            rule: chain.rules[i],
            ruleOccurrence: i < ruleOccurrences.length ? ruleOccurrences[i] : 0,
            onEdit: () => onEditRule(i),
            onDuplicate: () => onDuplicateRule(i),
            onDelete: () => onDeleteRule(i),
            onToggleEnabled: (enabled) => onToggleRuleEnabled(i, enabled),
            ruleStats: ruleStats,
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: M3EButton.icon(
            onPressed: onAddRule,
            icon: const Icon(Icons.add_rounded),
            label: Text(l10n.aclAddRule),
            style: M3EButtonStyle.tonal,
          ),
        ),
      ],
    );
  }
}
