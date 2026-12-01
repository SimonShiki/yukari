import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../controllers/settings/app_proxy_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../models/installed_app.dart';
import '../../../widgets/context_menu/m3e_menu_anchor.dart';

/// Sort menu in the App Proxy app bar, reusing [M3EMenuAnchor] with two
/// expressive menu groups (sort field and sort direction).
class AppProxySortMenu extends StatefulWidget {
  const AppProxySortMenu({super.key, required this.controller});

  final AppProxyController controller;

  @override
  State<AppProxySortMenu> createState() => _AppProxySortMenuState();
}

class _AppProxySortMenuState extends State<AppProxySortMenu> {
  final _buttonKey = GlobalKey();

  void _open(M3EMenuAnchorController menu) {
    if (menu.isOpen) return menu.close();
    final box = _buttonKey.currentContext!.findRenderObject()! as RenderBox;
    menu.openAt(box.localToGlobal(Offset.zero) & box.size);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SignalBuilder(
      builder: (context) {
        final sortBy = widget.controller.sortBy.value;
        final asc = widget.controller.ascending.value;
        return M3EMenuAnchor(
          groups: [
            [
              M3EMenuAction(
                label: l10n.appProxySortByName,
                selected: sortBy == AppSortBy.name,
                onPressed: () => widget.controller.setSortBy(AppSortBy.name),
              ),
              M3EMenuAction(
                label: l10n.appProxySortByPackage,
                selected: sortBy == AppSortBy.packageName,
                onPressed: () =>
                    widget.controller.setSortBy(AppSortBy.packageName),
              ),
              M3EMenuAction(
                label: l10n.appProxySortByInstallDate,
                selected: sortBy == AppSortBy.installDate,
                onPressed: () =>
                    widget.controller.setSortBy(AppSortBy.installDate),
              ),
              M3EMenuAction(
                label: l10n.appProxySortByUpdateDate,
                selected: sortBy == AppSortBy.updateDate,
                onPressed: () =>
                    widget.controller.setSortBy(AppSortBy.updateDate),
              ),
            ],
            [
              M3EMenuAction(
                label: l10n.appProxySortAscending,
                selected: asc,
                onPressed: () => widget.controller.setAscending(true),
              ),
              M3EMenuAction(
                label: l10n.appProxySortDescending,
                selected: !asc,
                onPressed: () => widget.controller.setAscending(false),
              ),
            ],
          ],
          childBuilder: (context, menu) => IconButton(
            key: _buttonKey,
            tooltip: l10n.appProxySortTooltip,
            onPressed: () => _open(menu),
            icon: const Icon(Icons.sort_rounded),
          ),
        );
      },
    );
  }
}

/// Filter menu in the App Proxy app bar, reusing [M3EMenuAnchor].
class AppProxyFilterMenu extends StatefulWidget {
  const AppProxyFilterMenu({super.key, required this.controller});

  final AppProxyController controller;

  @override
  State<AppProxyFilterMenu> createState() => _AppProxyFilterMenuState();
}

class _AppProxyFilterMenuState extends State<AppProxyFilterMenu> {
  final _buttonKey = GlobalKey();

  void _open(M3EMenuAnchorController menu) {
    if (menu.isOpen) return menu.close();
    final box = _buttonKey.currentContext!.findRenderObject()! as RenderBox;
    menu.openAt(box.localToGlobal(Offset.zero) & box.size);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SignalBuilder(
      builder: (context) {
        final showSystem = widget.controller.showSystemApps.value;
        return M3EMenuAnchor(
          actions: [
            M3EMenuAction(
              label: l10n.appProxyFilterUserOnly,
              selected: !showSystem,
              onPressed: () => widget.controller.setShowSystemApps(false),
            ),
            M3EMenuAction(
              label: l10n.appProxyFilterIncludeSystem,
              selected: showSystem,
              onPressed: () => widget.controller.setShowSystemApps(true),
            ),
          ],
          childBuilder: (context, menu) => Badge(
            isLabelVisible: showSystem,
            child: IconButton(
              key: _buttonKey,
              tooltip: l10n.appProxyFilterTooltip,
              onPressed: () => _open(menu),
              icon: const Icon(Icons.more_vert_rounded),
            ),
          ),
        );
      },
    );
  }
}
