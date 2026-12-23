import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/acl.dart';
import 'package:yukari_core/models/acl_stats.dart';

import '../../../l10n/l10n.dart';
import '../../../utils/acl_stats_matcher.dart';

/// Displays runtime packet and byte hit counters for an ACL rule.
class AclRuleHitBadge extends StatelessWidget {
  const AclRuleHitBadge.stat({
    super.key,
    required AclRuleStat this._stat,
  }) : _rule = null,
       _ruleStats = null,
       _matchedStats = null,
       _chainIndex = 0,
       _ruleIndex = 0,
       _occurrence = 0;

  /// Subscribes only this badge to [ruleStats] so periodic polling never
  /// rebuilds the surrounding reorderable rule list.
  const AclRuleHitBadge.live({
    super.key,
    required AclRule this._rule,
    required ReadonlySignal<List<AclRuleStat>> this._ruleStats,
    this._occurrence = 0,
  }) : _stat = null,
       _matchedStats = null,
       _chainIndex = 0,
       _ruleIndex = 0;

  /// Subscribes only this badge to a 1-to-1 [AclStatsMatch] slot.
  const AclRuleHitBadge.matched({
    super.key,
    required ReadonlySignal<AclStatsMatch> this._matchedStats,
    required this._chainIndex,
    required this._ruleIndex,
  }) : _stat = null,
       _rule = null,
       _ruleStats = null,
       _occurrence = 0;

  final AclRuleStat? _stat;
  final AclRule? _rule;
  final ReadonlySignal<List<AclRuleStat>>? _ruleStats;
  final ReadonlySignal<AclStatsMatch>? _matchedStats;
  final int _chainIndex;
  final int _ruleIndex;
  final int _occurrence;

  @override
  Widget build(BuildContext context) {
    if (_stat case final stat?) return _badge(context, stat);
    if (_matchedStats case final matchedStats?) {
      return SignalBuilder(
        builder: (context) {
          final matched = matchedStats.value.statAt(_chainIndex, _ruleIndex);
          if (matched == null) return const SizedBox.shrink();
          return _badge(context, matched);
        },
      );
    }
    final rule = _rule;
    final ruleStats = _ruleStats;
    if (rule == null || ruleStats == null) return const SizedBox.shrink();
    return SignalBuilder(
      builder: (context) {
        final matched = matchRuleStat(
          rule,
          ruleStats.value,
          occurrence: _occurrence,
        );
        if (matched == null) return const SizedBox.shrink();
        return _badge(context, matched);
      },
    );
  }

  Widget _badge(BuildContext context, AclRuleStat stat) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasHits = stat.packetCount > 0;
    return Badge(
      backgroundColor: hasHits
          ? colors.tertiaryContainer
          : colors.surfaceContainerHighest,
      textColor: hasHits
          ? colors.onTertiaryContainer
          : colors.onSurfaceVariant,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      label: Text(
        formatAclHitCount(stat.packetCount, stat.byteCount, context.l10n),
        style: theme.textTheme.labelSmall,
      ),
    );
  }
}
