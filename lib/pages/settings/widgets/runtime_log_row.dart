import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yukari_core/models/models.dart';

import '../../../l10n/l10n.dart';
import '../../../widgets/log_view/log_view_parts.dart';
import '../../../widgets/overflow_text/overflow_text.dart';

/// Segmented expandable row for one [RuntimeLogEntry], styled to match the
/// app's per-network log tiles without mounting a selection controller per row.
class RuntimeLogRow extends StatelessWidget {
  const RuntimeLogRow({
    super.key,
    required this.entry,
    required this.index,
    required this.totalCount,
    required this.expanded,
    required this.onToggle,
    required this.onCopy,
  });

  final RuntimeLogEntry entry;
  final int index;
  final int totalCount;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (shape, container, onContainer, icon) = switch (entry.level) {
      RuntimeLogLevel.error => (
        Shapes.softBurst,
        colors.errorContainer,
        colors.onErrorContainer,
        Icons.error_outline_rounded,
      ),
      RuntimeLogLevel.warn => (
        Shapes.pentagon,
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
        Icons.warning_amber_rounded,
      ),
      RuntimeLogLevel.info => (
        Shapes.c9SidedCookie,
        colors.primaryContainer,
        colors.onPrimaryContainer,
        Icons.info_outline_rounded,
      ),
      RuntimeLogLevel.debug => (
        Shapes.c4SidedCookie,
        colors.secondaryContainer,
        colors.onSecondaryContainer,
        Icons.bug_report_outlined,
      ),
      RuntimeLogLevel.trace || RuntimeLogLevel.off => (
        Shapes.circle,
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
        Icons.grain_rounded,
      ),
    };

    return M3EExpandableSegmentedItem(
      index: index,
      totalCount: totalCount,
      isExpanded: expanded,
      onToggle: onToggle,
      header: M3EListItem(
        leading: M3EContainer(
          shape,
          width: 40,
          height: 40,
          color: container,
          child: Icon(icon, size: 20, color: onContainer),
        ),
        headline: OverflowText(entry.message, maxLines: 2),
        supportingText: Text(
          '${formatLogClock(entry.time)} · ${entry.level.name.toUpperCase()} · ${entry.target}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      childCount: 1,
      childBuilder: (context, _) => _details(context),
    );
  }

  Widget _details(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final variant = theme.colorScheme.onSurfaceVariant;
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SelectionArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _field(
                    textTheme,
                    variant,
                    l10n.runtimeLogsDetailTime,
                    entry.time.toLocal().toIso8601String(),
                  ),
                  _field(
                    textTheme,
                    variant,
                    l10n.runtimeLogsDetailTarget,
                    '${entry.target} (#${entry.seq})',
                  ),
                  _field(
                    textTheme,
                    variant,
                    l10n.runtimeLogsDetailMessage,
                    entry.message,
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: l10n.runtimeLogsCopyLine,
            onPressed: onCopy,
            icon: const Icon(Icons.content_copy_rounded),
          ),
        ],
      ),
    );
  }

  static Widget _field(
    TextTheme textTheme,
    Color labelColor,
    String label,
    String value,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: textTheme.labelSmall?.copyWith(color: labelColor)),
        Text(value, style: textTheme.bodySmall?.merge(logMonospaceStyle)),
      ],
    ),
  );
}
