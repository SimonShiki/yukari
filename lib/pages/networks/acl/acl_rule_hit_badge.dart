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
       _ruleStats = null;

  /// Subscribes only this badge to [ruleStats] so periodic polling never
  /// rebuilds the surrounding reorderable rule list.
  const AclRuleHitBadge.live({
    super.key,
    required AclRule this._rule,
    required ReadonlySignal<List<AclRuleStat>> this._ruleStats,
  }) : _stat = null;

  final AclRuleStat? _stat;
  final AclRule? _rule;
  final ReadonlySignal<List<AclRuleStat>>? _ruleStats;

  @override
  Widget build(BuildContext context) {
    if (_stat case final stat?) return _badge(context, stat);
    final rule = _rule;
    final ruleStats = _ruleStats;
    if (rule == null || ruleStats == null) return const SizedBox.shrink();
    return SignalBuilder(
      builder: (context) {
        final matched = matchRuleStat(rule, ruleStats.value);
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
