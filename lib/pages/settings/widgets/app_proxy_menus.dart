import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../controllers/settings/app_proxy_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../models/installed_app.dart';
import '../../../widgets/context_menu/m3e_menu_anchor.dart';

/// Sort menu in the App Proxy app bar, reusing [M3EMenuAnchor] with two
/// expressive menu groups (sort field and sort direction).
class AppProxySortMenu extends StatelessWidget {
  const AppProxySortMenu({super.key, required this.controller});

  final AppProxyController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SignalBuilder(
      builder: (context) {
        final sortBy = controller.sortBy.value;
        final asc = controller.ascending.value;
        return M3EMenuAnchor(
          groups: [
            [
              M3EMenuAction(
                label: l10n.appProxySortByName,
                selected: sortBy == AppSortBy.name,
                onPressed: () => controller.setSortBy(AppSortBy.name),
              ),
              M3EMenuAction(
                label: l10n.appProxySortByPackage,
                selected: sortBy == AppSortBy.packageName,
                onPressed: () => controller.setSortBy(AppSortBy.packageName),
              ),
              M3EMenuAction(
                label: l10n.appProxySortByInstallDate,
                selected: sortBy == AppSortBy.installDate,
                onPressed: () => controller.setSortBy(AppSortBy.installDate),
              ),
              M3EMenuAction(
                label: l10n.appProxySortByUpdateDate,
                selected: sortBy == AppSortBy.updateDate,
                onPressed: () => controller.setSortBy(AppSortBy.updateDate),
              ),
            ],
            [
              M3EMenuAction(
                label: l10n.appProxySortAscending,
                selected: asc,
                onPressed: () => controller.setAscending(true),
              ),
              M3EMenuAction(
                label: l10n.appProxySortDescending,
                selected: !asc,
                onPressed: () => controller.setAscending(false),
              ),
            ],
          ],
          childBuilder: (context, menu) => IconButton(
            tooltip: l10n.appProxySortTooltip,
            onPressed: menu.toggleFromAnchor,
            icon: const Icon(Icons.sort_rounded),
          ),
        );
      },
    );
  }
}

/// Filter menu in the App Proxy app bar, reusing [M3EMenuAnchor].
class AppProxyFilterMenu extends StatelessWidget {
  const AppProxyFilterMenu({super.key, required this.controller});

  final AppProxyController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SignalBuilder(
      builder: (context) {
        final showSystem = controller.showSystemApps.value;
        return M3EMenuAnchor(
          actions: [
            M3EMenuAction(
              label: l10n.appProxyFilterUserOnly,
              selected: !showSystem,
              onPressed: () => controller.setShowSystemApps(false),
            ),
            M3EMenuAction(
              label: l10n.appProxyFilterIncludeSystem,
              selected: showSystem,
              onPressed: () => controller.setShowSystemApps(true),
            ),
          ],
          childBuilder: (context, menu) => IconButton(
            tooltip: l10n.appProxyFilterTooltip,
            onPressed: menu.toggleFromAnchor,
            icon: Badge(
              isLabelVisible: showSystem,
              child: const Icon(Icons.more_vert_rounded),
            ),
          ),
        );
      },
    );
  }
}
