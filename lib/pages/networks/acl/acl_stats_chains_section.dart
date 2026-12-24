import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/acl.dart';
import 'package:yukari_core/models/acl_stats.dart';

import '../../../controllers/networks/acl_stats_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../utils/acl_stats_matcher.dart';
import '../../../widgets/form_section/form_segments.dart';
import '../../../widgets/list_editor/list_editor_segments.dart';
import '../../../widgets/metadata_chip/metadata_chip.dart';
import '../../../widgets/overflow_text/overflow_text.dart';
import 'acl_rule_summary.dart';
import 'acl_stats_rule_row.dart';

/// Read-only flat sections showing configured ACL chains with live hit badges
/// and any unmatched runtime-synthesized rules (such as port whitelists).
class AclStatsChainsSection extends StatelessWidget {
  const AclStatsChainsSection({super.key, required this.controller});

  final AclStatsController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SignalBuilder(
      builder: (context) {
        if (!controller.hasAnyRuleStats.value) {
          return FormSegments(
            children: [
              EmptyListSegment(
                icon: Icons.policy_outlined,
                text: l10n.aclStatsNoRuntimeRules,
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SignalBuilder(
              builder: (context) {
                final chains = controller.chains.value;
                if (chains.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 28,
                  children: [
                    for (var i = 0; i < chains.length; i++)
                      _ChainStatsSection(
                        chainIndex: i,
                        chain: chains[i],
                        hitCountAt: controller.hitCountAt,
                      ),
                  ],
                );
              },
            ),
            SignalBuilder(
              builder: (context) {
                final unmatched = controller.unmatchedRules.value;
                if (unmatched.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: EdgeInsets.only(
                    top: controller.hasConfiguredChains.value ? 28 : 0,
                  ),
                  child: _UnmatchedStatsSection(rules: unmatched),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _ChainStatsSection extends StatelessWidget {
  const _ChainStatsSection({
    required this.chainIndex,
    required this.chain,
    required this.hitCountAt,
  });

  final int chainIndex;
  final AclChain chain;
  final ReadonlySignal<AclRuleHitCount?> Function(int chainIndex, int ruleIndex)
  hitCountAt;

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
        M3EListItem(
          contentPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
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
          supportingText: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              MetadataChip(aclChainTypeLabel(chain.chainType, l10n)),
              Badge(
                backgroundColor: defaultBg,
                textColor: defaultFg,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                label: Text(
                  aclDefaultActionLabel(chain.defaultAction, l10n),
                  style: theme.textTheme.labelSmall,
                ),
              ),
              if (!chain.enabled)
                Badge(
                  backgroundColor: colors.surfaceContainerHighest,
                  textColor: colors.onSurfaceVariant,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  label: Text(
                    l10n.aclStatsChainDisabled,
                    style: theme.textTheme.labelSmall,
                  ),
                ),
            ],
          ),
        ),
        if (chain.rules.isEmpty)
          FormSegments(
            children: [
              EmptyListSegment(
                icon: Icons.rule_rounded,
                text: l10n.aclChainNoRules,
              ),
            ],
          )
        else
          M3ESegmentedList(
            itemCount: chain.rules.length,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            itemBuilder: (context, index) => AclStatsRuleRow.live(
              rule: chain.rules[index],
              hitCount: hitCountAt(chainIndex, index),
            ),
          ),
      ],
    );
  }
}

class _UnmatchedStatsSection extends StatelessWidget {
  const _UnmatchedStatsSection({required this.rules});

  final List<AclRuleStat> rules;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            spacing: 8,
            children: [
              Icon(Icons.tune_rounded, size: 20, color: colors.primary),
              Text(
                l10n.aclStatsOtherRules,
                style: theme.emphasizedTextTheme.titleSmall?.copyWith(
                  color: colors.primary,
                ),
              ),
            ],
          ),
        ),
        M3ESegmentedList(
          itemCount: rules.length,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          itemBuilder: (context, index) {
            final entry = rules[index];
            return AclStatsRuleRow(rule: entry.rule, stat: entry);
          },
        ),
      ],
    );
  }
}
