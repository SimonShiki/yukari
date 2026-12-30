import 'package:m3e_core/m3e_core.dart' show M3EButton, M3EButtonStyle;
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/models.dart';

import '../../../controllers/settings/runtime_logs_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../utils/design_tokens.dart';
import '../../../widgets/inline_banner/inline_banner.dart';
import 'runtime_log_settings_sheet.dart';

/// Status banners shown above the runtime log filter bar when logging is off
/// or older buffered lines were dropped before being read.
class RuntimeLogsStatusBanners extends StatelessWidget {
  const RuntimeLogsStatusBanners({super.key, required this.controller});

  final RuntimeLogsController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppLayout.readableMaxWidth),
        child: Column(
          children: [
            SignalBuilder(
              builder: (context) {
                if (controller.logLevel.value != RuntimeLogLevel.off) {
                  return const SizedBox.shrink();
                }
                return InlineBanner(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  message: l10n.runtimeLogsDisabledHint,
                  action: M3EButton(
                    style: M3EButtonStyle.tonal,
                    onPressed: () =>
                        controller.setLogLevel(RuntimeLogLevel.info),
                    child: Text(l10n.settingsLogLevelInfo),
                  ),
                );
              },
            ),
            SignalBuilder(
              builder: (context) {
                if (!controller.dropped.value) return const SizedBox.shrink();
                return InlineBanner(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  tone: InlineBannerTone.warning,
                  icon: Icons.warning_amber_rounded,
                  message: l10n.runtimeLogsDroppedBanner,
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Horizontally scrollable per-level filter chips for the runtime logs page.
class RuntimeLogsFilterChips extends StatelessWidget {
  const RuntimeLogsFilterChips({super.key, required this.controller});

  static const _filterLevels = [
    RuntimeLogLevel.error,
    RuntimeLogLevel.warn,
    RuntimeLogLevel.info,
    RuntimeLogLevel.debug,
    RuntimeLogLevel.trace,
  ];

  final RuntimeLogsController controller;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppLayout.readableMaxWidth),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            spacing: 8,
            children: [
              _chip(null),
              for (final level in _filterLevels) _chip(level),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _chip(RuntimeLogLevel? level) => SignalBuilder(
    builder: (context) {
      final l10n = context.l10n;
      final selected = controller.chipSelected(level).value;
      final count = controller.chipCount(level).value;
      final label = level == null
          ? l10n.runtimeLogsFilterAll
          : runtimeLogLevelLabel(l10n, level);
      return FilterChip(
        label: Text('$label $count'),
        selected: selected,
        onSelected: level != null && count == 0 && !selected
            ? null
            : (_) => controller.setFilterLevel(level),
      );
    },
  );
}
