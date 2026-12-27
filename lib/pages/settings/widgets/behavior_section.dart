import 'package:go_router/go_router.dart';
import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/models.dart';

import '../../../controllers/settings/backend_settings_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/form_section/form_section.dart';
import '../../../widgets/form_section/form_segments.dart';
import '../../../widgets/select_item/select_item.dart';
import 'runtime_log_settings_sheet.dart';

/// What the app does around launch, closing, and runtime logging.
///
/// The start-on-boot and tray rows appear only where the OS supports them, and
/// the tray row waits for the tray controller to report a real tray icon.
class BehaviorSection extends StatelessWidget {
  const BehaviorSection({super.key, required this.controller});

  final BackendSettingsController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SignalBuilder(
      builder: (context) {
        final showStartOnBoot = controller.startOnBootSupported;
        final showTray =
            controller.traySupported && controller.trayAvailable.value;
        final showRuntimeLogs = controller.showRuntimeLogs.value;
        return FormSection(
          title: l10n.settingsBehavior,
          icon: Icons.tune_rounded,
          children: [
            if (showStartOnBoot)
              // Only the row that changes state rebuilds; the section frame
              // does not.
              SignalBuilder(
                builder: (context) => SwitchSegment(
                  icon: Icons.rocket_launch_outlined,
                  title: l10n.settingsStartOnBoot,
                  subtitle: l10n.settingsStartOnBootDescription,
                  value: controller.startOnBoot.value,
                  onChanged: controller.setStartOnBoot,
                ),
              ),
            if (showTray)
              SignalBuilder(
                builder: (context) => SwitchSegment(
                  icon: Icons.vertical_align_bottom_rounded,
                  title: l10n.settingsUseSystemTray,
                  subtitle: l10n.settingsUseSystemTrayDescription,
                  value: controller.useSystemTray.value,
                  onChanged: controller.setUseSystemTray,
                ),
              ),
            SignalBuilder(
              builder: (context) => SwitchSegment(
                icon: Icons.system_update_rounded,
                title: l10n.settingsAutoCheckUpdates,
                subtitle: l10n.settingsAutoCheckUpdatesDescription,
                value: controller.autoCheckUpdates.value,
                onChanged: controller.setAutoCheckUpdates,
              ),
            ),
            SignalBuilder(
              builder: (context) => SelectItem<RuntimeLogLevel>(
                icon: Icons.article_outlined,
                label: l10n.settingsLogLevel,
                supportingText: l10n.settingsLogLevelDescription,
                value: controller.logLevel.value,
                options: RuntimeLogLevel.values,
                labelOf: (level) => runtimeLogLevelLabel(l10n, level),
                onSelected: controller.selectLogLevel,
              ),
            ),
            if (showRuntimeLogs)
              InkWell(
                onTap: () => context.push('/settings/runtime-logs'),
                onHighlightChanged: (pressed) =>
                    FormSegments.notifyPressed(context, pressed),
                child: M3EListItem(
                  leading: const Icon(Icons.terminal_rounded),
                  headline: Text(l10n.runtimeLogsTitle),
                  supportingText: Text(l10n.runtimeLogsRowDescription),
                  trailing: const Icon(Icons.chevron_right_rounded),
                ),
              ),
          ],
        );
      },
    );
  }
}
