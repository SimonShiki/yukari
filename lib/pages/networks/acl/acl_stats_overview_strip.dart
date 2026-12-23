import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../controllers/networks/acl_stats_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../utils/byte_units.dart';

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
