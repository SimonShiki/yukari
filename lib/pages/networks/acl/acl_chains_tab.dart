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
class AclChainsTab extends StatefulWidget {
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

  @override
  State<AclChainsTab> createState() => _AclChainsTabState();
}

class _AclChainsTabState extends State<AclChainsTab> {
  AclEditorController get _c => widget.controller;
  Computed<AclStatsMatch>? _matchedStats;
  final _slotHits = <(int, int), Computed<AclRuleHitCount?>>{};

  @override
  void initState() {
    super.initState();
    _bindStats();
  }

  @override
  void didUpdateWidget(covariant AclChainsTab old) {
    super.didUpdateWidget(old);
    if (!identical(old.controller, _c) ||
        !identical(old.ruleStats, widget.ruleStats)) {
      _unbindStats();
      _bindStats();
    }
  }

  @override
  void dispose() {
    _unbindStats();
    super.dispose();
  }

  void _bindStats() {
    final stats = widget.ruleStats;
    if (stats == null) return;
    _matchedStats = computed(
      () => matchAclRuleStats(_c.chains.value, stats.value),
    );
  }

  void _unbindStats() {
    for (final slot in _slotHits.values) {
      slot.dispose();
    }
    _slotHits.clear();
    _matchedStats?.dispose();
    _matchedStats = null;
  }

  ReadonlySignal<AclRuleHitCount?> _hitCountAt(int c, int r) =>
      _slotHits.putIfAbsent(
        (c, r),
        () => computed(() {
          final s = _matchedStats!.value.statAt(c, r);
          return s == null
              ? null
              : (packetCount: s.packetCount, byteCount: s.byteCount);
        })..peek(),
      );

  Future<void> _editChain(BuildContext ctx, int i, AclChain chain) async {
    final updated = await showAclChainDialog(ctx, chain: chain);
    if (updated != null) _c.updateChain(i, updated);
  }

  Future<void> _deleteChain(BuildContext ctx, int i, AclChain chain) async {
    final l10n = ctx.l10n;
    if (await showConfirmDialog(
      ctx,
      icon: Icons.delete_outline_rounded,
      title: l10n.aclDeleteChainTitle(chain.name),
      message: l10n.aclDeleteChainDescription,
      confirmLabel: l10n.aclDeleteChain,
      destructive: true,
    )) {
      _c.removeChain(i);
    }
  }

  Future<void> _addRule(BuildContext ctx, int i) async {
    final created = await showAclRuleDialog(
      ctx,
      defaultPriority: _c.suggestedNextPriority(i),
      declaredGroups: _c.declaredGroupNames.peek(),
    );
    if (created != null) _c.addRule(i, created);
  }

  Future<void> _editRule(BuildContext ctx, int c, int r, AclRule rule) async {
    final updated = await showAclRuleDialog(
      ctx,
      rule: rule,
      defaultPriority: rule.priority,
      declaredGroups: _c.declaredGroupNames.peek(),
    );
    if (updated != null) _c.updateRule(c, r, updated);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SignalBuilder(
      builder: (context) {
        final chains = _c.chains.value;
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
                  onPressed: widget.onPickTemplate,
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: Text(l10n.aclMenuFromTemplate),
                  style: M3EButtonStyle.tonal,
                ),
                M3EButton.icon(
                  onPressed: widget.onAddChain,
                  icon: const Icon(Icons.add),
                  label: Text(l10n.aclAddChain),
                ),
              ],
            ),
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 32,
                children: [
                  for (var i = 0; i < chains.length; i++)
                    AclChainCard(
                      key: ValueKey('acl-chain-$i-${chains[i].name}'),
                      chainIndex: i,
                      chain: chains[i],
                      ruleKeyBuilder: (r) => _c.ruleKey(i, r),
                      onToggleChainEnabled: (on) =>
                          _c.toggleChainEnabled(i, on),
                      onEditChain: () => _editChain(context, i, chains[i]),
                      onDeleteChain: () => _deleteChain(context, i, chains[i]),
                      onAddRule: () => _addRule(context, i),
                      onEditRule: (r) =>
                          _editRule(context, i, r, chains[i].rules[r]),
                      onDuplicateRule: (r) => _c.duplicateRule(i, r),
                      onDeleteRule: (r) => _c.removeRule(i, r),
                      onToggleRuleEnabled: (r, on) =>
                          _c.toggleRuleEnabled(i, r, on),
                      onReorderRule: (a, b) => _c.reorderRule(i, a, b),
                      hitCountBuilder: _matchedStats == null
                          ? null
                          : (r) => _hitCountAt(i, r),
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
