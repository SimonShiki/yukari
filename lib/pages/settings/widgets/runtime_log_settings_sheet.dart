import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/models.dart';

import '../../../controllers/settings/runtime_logs_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../signals/settings.dart';
import '../../../widgets/form_section/form_segments.dart';
import '../../../widgets/select_item/select_item.dart';

/// Opens the M3E modal bottom sheet for tweaking runtime log settings in place.
Future<void> showRuntimeLogSettingsSheet(
  BuildContext context,
  RuntimeLogsController controller,
) => showM3EModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  // Return M3EBottomSheet directly so showM3EModalBottomSheet does not double-wrap.
  builder: (sheetContext) => M3EBottomSheet(
    title: Text(
      sheetContext.l10n.runtimeLogsSettingsTitle,
      style: Theme.of(sheetContext).textTheme.titleMedium,
    ),
    child: _RuntimeLogSettingsContent(controller: controller),
  ),
);

class _RuntimeLogSettingsContent extends StatelessWidget {
  const _RuntimeLogSettingsContent({required this.controller});

  final RuntimeLogsController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    // Shrink-wraps tightly on desktop while staying scrollable on small viewports.
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              l10n.runtimeLogsSettingsDescription,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          FormSegments(
            children: [
              SignalBuilder(
                builder: (context) => SelectItem<RuntimeLogLevel>(
                  icon: Icons.article_outlined,
                  label: l10n.settingsLogLevel,
                  supportingText: l10n.settingsLogLevelDescription,
                  value: controller.logLevel.value,
                  options: RuntimeLogLevel.values,
                  labelOf: (level) => runtimeLogLevelLabel(l10n, level),
                  onSelected: controller.setLogLevel,
                ),
              ),
              SignalBuilder(
                builder: (context) => SelectItem<int>(
                  icon: Icons.format_list_numbered_rounded,
                  label: l10n.runtimeLogsMaxCount,
                  supportingText: l10n.runtimeLogsMaxCountDescription,
                  value: controller.maxEntries.value,
                  options: BehaviorSettings.runtimeLogLimitOptions,
                  labelOf: (count) => '$count',
                  onSelected: controller.setMaxEntries,
                ),
              ),
              SignalBuilder(
                builder: (context) => SelectItem<Duration>(
                  icon: Icons.schedule_rounded,
                  label: l10n.runtimeLogsPollInterval,
                  supportingText: l10n.runtimeLogsPollIntervalDescription,
                  value: controller.pollInterval.value,
                  options: BehaviorSettings.runtimeLogPollOptions,
                  labelOf: (interval) => interval.inMilliseconds < 1000
                      ? '${interval.inMilliseconds} ms'
                      : '${interval.inSeconds} s',
                  onSelected: controller.setPollInterval,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Localized display label for a [RuntimeLogLevel].
String runtimeLogLevelLabel(AppLocalizations l10n, RuntimeLogLevel level) =>
    switch (level) {
      RuntimeLogLevel.off => l10n.settingsLogLevelOff,
      RuntimeLogLevel.error => l10n.settingsLogLevelError,
      RuntimeLogLevel.warn => l10n.settingsLogLevelWarn,
      RuntimeLogLevel.info => l10n.settingsLogLevelInfo,
      RuntimeLogLevel.debug => l10n.settingsLogLevelDebug,
      RuntimeLogLevel.trace => l10n.settingsLogLevelTrace,
    };
