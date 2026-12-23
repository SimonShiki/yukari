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
       _hitCount = null,
       _occurrence = 0;

  /// Subscribes only this badge to [ruleStats], deriving its own primitive
  /// counter record so sibling rules do not rebuild when unrelated rules tick.
  const AclRuleHitBadge.live({
    super.key,
    required AclRule this._rule,
    required ReadonlySignal<List<AclRuleStat>> this._ruleStats,
    this._occurrence = 0,
  }) : _stat = null,
       _hitCount = null;

  /// Subscribes only this badge to a single rule slot's primitive hit record.
  const AclRuleHitBadge.matched({
    super.key,
    required ReadonlySignal<AclRuleHitCount?> this._hitCount,
  }) : _stat = null,
       _rule = null,
       _ruleStats = null,
       _occurrence = 0;

  final AclRuleStat? _stat;
  final AclRule? _rule;
  final ReadonlySignal<List<AclRuleStat>>? _ruleStats;
  final ReadonlySignal<AclRuleHitCount?>? _hitCount;
  final int _occurrence;

  @override
  Widget build(BuildContext context) {
    if (_stat case final stat?) {
      return _badge(context, stat.packetCount, stat.byteCount);
    }
    if (_hitCount case final hitCount?) {
      return SignalBuilder(
        builder: (context) => switch (hitCount.value) {
          final count? => _badge(context, count.packetCount, count.byteCount),
          null => const SizedBox.shrink(),
        },
      );
    }
    final rule = _rule;
    final ruleStats = _ruleStats;
    if (rule == null || ruleStats == null) return const SizedBox.shrink();
    return _LiveHitBadge(
      rule: rule,
      ruleStats: ruleStats,
      occurrence: _occurrence,
    );
  }

  static Widget _badge(BuildContext context, int packetCount, int byteCount) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasHits = packetCount > 0;
    return Badge(
      backgroundColor: hasHits
          ? colors.tertiaryContainer
          : colors.surfaceContainerHighest,
      textColor: hasHits
          ? colors.onTertiaryContainer
          : colors.onSurfaceVariant,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      label: Text(
        formatAclHitCount(packetCount, byteCount, context.l10n),
        style: theme.textTheme.labelSmall,
      ),
    );
  }
}

class _LiveHitBadge extends StatefulWidget {
  const _LiveHitBadge({
    required this.rule,
    required this.ruleStats,
    required this.occurrence,
  });

  final AclRule rule;
  final ReadonlySignal<List<AclRuleStat>> ruleStats;
  final int occurrence;

  @override
  State<_LiveHitBadge> createState() => _LiveHitBadgeState();
}

class _LiveHitBadgeState extends State<_LiveHitBadge> {
  late Computed<AclRuleHitCount?> _hitCount = _createComputed();

  Computed<AclRuleHitCount?> _createComputed() => computed(() {
    final matched = matchRuleStat(
      widget.rule,
      widget.ruleStats.value,
      occurrence: widget.occurrence,
    );
    return matched == null
        ? null
        : (packetCount: matched.packetCount, byteCount: matched.byteCount);
  })..peek();

  @override
  void didUpdateWidget(covariant _LiveHitBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.rule, widget.rule) ||
        !identical(oldWidget.ruleStats, widget.ruleStats) ||
        oldWidget.occurrence != widget.occurrence) {
      _hitCount.dispose();
      _hitCount = _createComputed();
    }
  }

  @override
  void dispose() {
    _hitCount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) => switch (_hitCount.value) {
      final count? => AclRuleHitBadge._badge(
        context,
        count.packetCount,
        count.byteCount,
      ),
      null => const SizedBox.shrink(),
    },
  );
}
