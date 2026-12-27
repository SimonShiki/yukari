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

/// Android-only per-app proxy settings grouped under "Networks".
class NetworksSection extends StatelessWidget {
  const NetworksSection({super.key, required this.controller});

  final BackendSettingsController controller;

  @override
  Widget build(BuildContext context) {
    if (!controller.appProxySupported) return const SizedBox.shrink();
    final l10n = context.l10n;

    return SignalBuilder(
      builder: (context) {
        final mode = controller.appProxyMode;
        final count = controller.appProxySelectedCount;
        return FormSection(
          title: l10n.navNetworks,
          icon: Icons.hub_outlined,
          children: [
            SelectItem<AppProxyMode>(
              icon: Icons.alt_route_rounded,
              label: l10n.settingsAppProxy,
              supportingText: switch (mode) {
                AppProxyMode.all => l10n.settingsAppProxyAllDescription,
                AppProxyMode.allow => l10n.settingsAppProxyAllowDescription,
                AppProxyMode.deny => l10n.settingsAppProxyDenyDescription,
              },
              value: mode,
              options: AppProxyMode.values,
              labelOf: (option) => switch (option) {
                AppProxyMode.all => l10n.settingsAppProxyModeAll,
                AppProxyMode.allow => l10n.settingsAppProxyModeAllow,
                AppProxyMode.deny => l10n.settingsAppProxyModeDeny,
              },
              onSelected: controller.selectAppProxyMode,
            ),
            if (mode != AppProxyMode.all)
              InkWell(
                onTap: () => context.push('/settings/app-proxy'),
                onHighlightChanged: (pressed) =>
                    FormSegments.notifyPressed(context, pressed),
                child: M3EListItem(
                  leading: Icon(
                    mode == AppProxyMode.allow
                        ? Icons.check_circle_outline_rounded
                        : Icons.block_rounded,
                  ),
                  headline: Text(
                    mode == AppProxyMode.allow
                        ? l10n.settingsAllowedApps
                        : l10n.settingsDeniedApps,
                  ),
                  supportingText: Text(
                    count == 0
                        ? l10n.settingsNoAppsSelected
                        : l10n.settingsSelectedAppsCount(count),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                ),
              ),
          ],
        );
      },
    );
  }
}
