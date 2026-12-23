import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/acl.dart';
import 'package:yukari_core/models/acl_stats.dart';

import '../../../controllers/networks/acl_editor_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../utils/acl_stats_matcher.dart';
import '../../../widgets/dialog/confirm_dialog.dart';
import '../../../widgets/empty_state/empty_state.dart';
import 'acl_chain_card.dart';
import 'acl_chain_dialog.dart';
import 'acl_rule_dialog.dart';

/// Chains tab of [AclEditorPage] with empty-state onboarding and chain cards.
class AclChainsTab extends StatelessWidget {
  const AclChainsTab({
    super.key,
    required this.controller,
    required this.onPickTemplate,
    required this.onAddChain,
    this.ruleStats,
  });

  final AclEditorController controller;
  final VoidCallback onPickTemplate;
  final VoidCallback onAddChain;
  final ReadonlySignal<List<AclRuleStat>>? ruleStats;

  Future<void> _editChain(
    BuildContext context,
    int index,
    AclChain chain,
  ) async {
    final updated = await showAclChainDialog(context, chain: chain);
    if (updated != null) controller.updateChain(index, updated);
  }

  Future<void> _deleteChain(
    BuildContext context,
    int index,
    AclChain chain,
  ) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      icon: Icons.delete_outline_rounded,
      title: l10n.aclDeleteChainTitle(chain.name),
      message: l10n.aclDeleteChainDescription,
      confirmLabel: l10n.aclDeleteChain,
      destructive: true,
    );
    if (confirmed) controller.removeChain(index);
  }

  Future<void> _addRule(BuildContext context, int chainIndex) async {
    final created = await showAclRuleDialog(
      context,
      defaultPriority: controller.suggestedNextPriority(chainIndex),
      declaredGroups: controller.declaredGroupNames.peek(),
    );
    if (created != null) controller.addRule(chainIndex, created);
  }

  Future<void> _editRule(
    BuildContext context,
    int chainIndex,
    int ruleIndex,
    AclRule rule,
  ) async {
    final updated = await showAclRuleDialog(
      context,
      rule: rule,
      defaultPriority: rule.priority,
      declaredGroups: controller.declaredGroupNames.peek(),
    );
    if (updated != null) controller.updateRule(chainIndex, ruleIndex, updated);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SignalBuilder(
      builder: (context) {
        final chains = controller.chains.value;
        if (chains.isEmpty) {
          return EmptyState(
            icon: Icons.policy_outlined,
            title: l10n.aclChainsEmptyTitle,
            message: l10n.aclChainsEmptyMessage,
            action: Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                M3EButton.icon(
                  onPressed: onPickTemplate,
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: Text(l10n.aclMenuFromTemplate),
                  style: M3EButtonStyle.tonal,
                ),
                M3EButton.icon(
                  onPressed: onAddChain,
                  icon: const Icon(Icons.add),
                  label: Text(l10n.aclAddChain),
                ),
              ],
            ),
          );
        }
        final occurrences = ruleOccurrencesByChain(chains);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 32,
                children: [
                  for (var index = 0; index < chains.length; index++)
                    AclChainCard(
                      key: ValueKey('acl-chain-$index-${chains[index].name}'),
                      chainIndex: index,
                      chain: chains[index],
                      ruleKeyBuilder: (ruleIndex) =>
                          controller.ruleKey(index, ruleIndex),
                      ruleOccurrences: occurrences[index],
                      onToggleChainEnabled: (enabled) =>
                          controller.toggleChainEnabled(index, enabled),
                      onEditChain: () =>
                          _editChain(context, index, chains[index]),
                      onDeleteChain: () =>
                          _deleteChain(context, index, chains[index]),
                      onAddRule: () => _addRule(context, index),
                      onEditRule: (ruleIndex) => _editRule(
                        context,
                        index,
                        ruleIndex,
                        chains[index].rules[ruleIndex],
                      ),
                      onDuplicateRule: (ruleIndex) =>
                          controller.duplicateRule(index, ruleIndex),
                      onDeleteRule: (ruleIndex) =>
                          controller.removeRule(index, ruleIndex),
                      onToggleRuleEnabled: (ruleIndex, enabled) => controller
                          .toggleRuleEnabled(index, ruleIndex, enabled),
                      onReorderRule: (oldIndex, newIndex) =>
                          controller.reorderRule(index, oldIndex, newIndex),
                      ruleStats: ruleStats,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
