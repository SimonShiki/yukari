import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/acl_stats.dart';

import '../../../l10n/l10n.dart';
import '../../../utils/acl_stats_matcher.dart';

/// Displays runtime packet and byte hit counters for an ACL rule.
class AclRuleHitBadge extends StatelessWidget {
  const AclRuleHitBadge.stat({super.key, required AclRuleStat this._stat})
    : _hitCount = null;

  /// Subscribes only this badge to a single rule slot's primitive hit record.
  const AclRuleHitBadge.matched({
    super.key,
    required ReadonlySignal<AclRuleHitCount?> this._hitCount,
  }) : _stat = null;

  final AclRuleStat? _stat;
  final ReadonlySignal<AclRuleHitCount?>? _hitCount;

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
    return const SizedBox.shrink();
  }

  static Widget _badge(BuildContext context, int packetCount, int byteCount) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasHits = packetCount > 0;
    return Badge(
      backgroundColor: hasHits
          ? colors.tertiaryContainer
          : colors.surfaceContainerHighest,
      textColor: hasHits ? colors.onTertiaryContainer : colors.onSurfaceVariant,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      label: Text(
        formatAclHitCount(packetCount, byteCount, context.l10n),
        style: theme.textTheme.labelSmall,
      ),
    );
  }
}
