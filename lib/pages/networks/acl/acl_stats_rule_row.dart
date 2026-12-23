import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/acl.dart';
import 'package:yukari_core/models/acl_stats.dart';

import '../../../l10n/l10n.dart';
import '../../../utils/acl_stats_matcher.dart';
import '../../../widgets/metadata_chip/metadata_chip.dart';
import '../../../widgets/overflow_text/overflow_text.dart';
import 'acl_rule_hit_badge.dart';
import 'acl_rule_summary.dart';

/// Read-only ACL rule row displaying static metadata and either a static or
/// fine-grained live hit badge.
class AclStatsRuleRow extends StatelessWidget {
  const AclStatsRuleRow({
    super.key,
    required this.rule,
    required AclRuleStat this._stat,
  }) : _matchedStats = null,
       _chainIndex = 0,
       _ruleIndex = 0;

  const AclStatsRuleRow.live({
    super.key,
    required this.rule,
    required ReadonlySignal<AclStatsMatch> this._matchedStats,
    required this._chainIndex,
    required this._ruleIndex,
  }) : _stat = null;

  final AclRule rule;
  final AclRuleStat? _stat;
  final ReadonlySignal<AclStatsMatch>? _matchedStats;
  final int _chainIndex;
  final int _ruleIndex;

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
              if (_stat case final current?)
                AclRuleHitBadge.stat(stat: current)
              else if (_matchedStats case final matched?)
                AclRuleHitBadge.matched(
                  matchedStats: matched,
                  chainIndex: _chainIndex,
                  ruleIndex: _ruleIndex,
                ),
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
