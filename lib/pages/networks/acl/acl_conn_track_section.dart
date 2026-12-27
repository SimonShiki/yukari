import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/acl.dart';
import 'package:yukari_core/models/acl_stats.dart';

import '../../../controllers/networks/acl_stats_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../utils/acl_stats_matcher.dart';
import '../../../utils/design_tokens.dart';
import '../../../widgets/form_section/form_segments.dart';
import '../../../widgets/list_editor/list_editor_segments.dart';
import '../../../widgets/metadata_chip/metadata_chip.dart';
import '../../../widgets/overflow_text/overflow_text.dart';
import 'acl_rule_summary.dart';

/// Expandable flat section displaying active `conn_track` entries.
class AclConnTrackSection extends StatelessWidget {
  const AclConnTrackSection({super.key, required this.controller});

  final AclStatsController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          child: InkWell(
            borderRadius: const BorderRadius.all(
              Radius.circular(AppRadii.medium),
            ),
            onTap: controller.toggleConnTrack,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                spacing: 8,
                children: [
                  Icon(
                    Icons.swap_horiz_rounded,
                    size: 20,
                    color: colors.primary,
                  ),
                  Text(
                    l10n.aclStatsConnTrackTitle,
                    style: theme.emphasizedTextTheme.titleSmall?.copyWith(
                      color: colors.primary,
                    ),
                  ),
                  SignalBuilder(
                    builder: (context) => Badge(
                      backgroundColor: colors.secondaryContainer,
                      textColor: colors.onSecondaryContainer,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      label: Text(
                        '${controller.connTrackCount.value}',
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                  ),
                  const Spacer(),
                  SignalBuilder(
                    builder: (context) => AnimatedRotation(
                      turns: controller.connTrackExpanded.value ? 0.5 : 0,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : Durations.medium2,
                      curve: Easing.emphasizedDecelerate,
                      child: Icon(
                        Icons.expand_more_rounded,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : Durations.medium4,
          curve: Easing.emphasizedDecelerate,
          alignment: Alignment.topCenter,
          child: SignalBuilder(
            builder: (context) {
              if (!controller.connTrackExpanded.value) {
                return const SizedBox.shrink();
              }
              final entries = controller.connTrack.value;
              if (entries.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: FormSegments(
                    children: [
                      EmptyListSegment(
                        icon: Icons.swap_horiz_rounded,
                        text: l10n.aclStatsConnTrackEmpty,
                      ),
                    ],
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(top: 4),
                child: M3ESegmentedList(
                  itemCount: entries.length,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  itemBuilder: (context, index) =>
                      _ConnTrackRow(entry: entries[index]),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ConnTrackRow extends StatelessWidget {
  const _ConnTrackRow({required this.entry});

  final AclConnTrackEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (stateLabel, stateBg, stateFg) = switch (entry.state.toLowerCase()) {
      'established' => (
        l10n.aclStatsConnStateEstablished,
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      'related' => (
        l10n.aclStatsConnStateRelated,
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      'invalid' => (
        l10n.aclStatsConnStateInvalid,
        colors.errorContainer,
        colors.onErrorContainer,
      ),
      final raw when raw.isNotEmpty => (
        entry.state,
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
      _ => (
        l10n.aclStatsConnStateUnknown,
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (entry.protocol != AclProtocol.unspecified)
              MetadataChip.protocol(aclProtocolLabel(entry.protocol, l10n)),
            Badge(
              backgroundColor: stateBg,
              textColor: stateFg,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              label: Text(stateLabel, style: theme.textTheme.labelSmall),
            ),
            Badge(
              backgroundColor: colors.surfaceContainerHighest,
              textColor: colors.onSurfaceVariant,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              label: Text(
                formatAclHitCount(entry.packetCount, entry.byteCount, l10n),
                style: theme.textTheme.labelSmall,
              ),
            ),
          ],
        ),
        OverflowText(
          '${entry.srcAddr} → ${entry.dstAddr}',
          style: theme.emphasizedTextTheme.bodyMedium?.copyWith(
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }
}
