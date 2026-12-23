import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/acl.dart';
import 'package:yukari_core/models/acl_stats.dart';

import '../../../controllers/networks/acl_stats_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../utils/acl_stats_matcher.dart';
import '../../../utils/byte_units.dart';
import '../../../widgets/form_section/form_segments.dart';
import '../../../widgets/list_editor/list_editor_segments.dart';
import '../../../widgets/metadata_chip/metadata_chip.dart';
import '../../../widgets/overflow_text/overflow_text.dart';
import 'acl_rule_hit_badge.dart';
import 'acl_rule_summary.dart';

/// Flat 3-metric overview strip for runtime ACL hit statistics.
class AclStatsOverviewStrip extends StatelessWidget {
  const AclStatsOverviewStrip({super.key, required this.controller});

  final AclStatsController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainer,
      borderRadius: const BorderRadius.all(Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            Expanded(
              child: SignalBuilder(
                builder: (context) => _Metric(
                  label: l10n.aclStatsTotalHits,
                  value: '${controller.totalRuleHits.value}',
                ),
              ),
            ),
            Expanded(
              child: SignalBuilder(
                builder: (context) => _Metric(
                  label: l10n.aclStatsTotalTraffic,
                  value: formatBytes(controller.totalRuleBytes.value),
                ),
              ),
            ),
            Expanded(
              child: SignalBuilder(
                builder: (context) => _Metric(
                  label: l10n.aclStatsActiveConnections,
                  value: '${controller.connTrackCount.value}',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(
          value,
          style: theme.emphasizedTextTheme.titleMedium?.copyWith(
            color: colors.onSurface,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Read-only flat sections showing configured ACL chains with runtime hit counts
/// and any unmatched runtime-synthesized rules (such as port whitelists).
class AclStatsChainsSection extends StatelessWidget {
  const AclStatsChainsSection({
    super.key,
    required this.acl,
    required this.stats,
  });

  final AclConfig? acl;
  final AclStats stats;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final chains = acl?.chains ?? const <AclChain>[];
    final unmatched = unmatchedRuleStats(acl, stats.rules);

    if (chains.isEmpty && unmatched.isEmpty) {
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
      spacing: 28,
      children: [
        for (final chain in chains)
          _ChainStatsSection(chain: chain, runtimeRules: stats.rules),
        if (unmatched.isNotEmpty)
          _UnmatchedStatsSection(rules: unmatched),
      ],
    );
  }
}

class _ChainStatsSection extends StatelessWidget {
  const _ChainStatsSection({
    required this.chain,
    required this.runtimeRules,
  });

  final AclChain chain;
  final List<AclRuleStat> runtimeRules;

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
      AclAction.allow => (colors.secondaryContainer, colors.onSecondaryContainer),
      AclAction.drop => (colors.errorContainer, colors.onErrorContainer),
      AclAction.noop => (colors.surfaceContainerHighest, colors.onSurfaceVariant),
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
            itemBuilder: (context, index) {
              final rule = chain.rules[index];
              return _RuleStatRow(
                rule: rule,
                stat: matchRuleStat(rule, runtimeRules),
              );
            },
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
            return _RuleStatRow(rule: entry.rule, stat: entry);
          },
        ),
      ],
    );
  }
}

class _RuleStatRow extends StatelessWidget {
  const _RuleStatRow({required this.rule, required this.stat});

  final AclRule rule;
  final AclRuleStat? stat;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (actionBg, actionFg) = switch (rule.action) {
      AclAction.allow => (colors.secondaryContainer, colors.onSecondaryContainer),
      AclAction.drop => (colors.errorContainer, colors.onErrorContainer),
      AclAction.noop => (colors.surfaceContainerHighest, colors.onSurfaceVariant),
    };
    final metaParts = <String>[
      if (rule.name.trim().isNotEmpty) rule.name.trim(),
      if (rule.description.trim().isNotEmpty) rule.description.trim(),
      l10n.aclSummaryPriority(rule.priority),
    ];

    return Opacity(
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
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                label: Text(
                  aclActionLabel(rule.action, l10n),
                  style: theme.textTheme.labelSmall,
                ),
              ),
              if (rule.protocol != AclProtocol.unspecified)
                MetadataChip.protocol(aclProtocolLabel(rule.protocol, l10n)),
              if (stat case final current?) AclRuleHitBadge.stat(stat: current),
            ],
          ),
          Text(
            formatAclRuleSummary(rule, l10n),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          OverflowText(
            metaParts.join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
