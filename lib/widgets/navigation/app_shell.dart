import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../l10n/l10n.dart';
import '../../utils/design_tokens.dart';
import 'top_page_view.dart';

/// The shell that hosts the top pages and the destination bar or rail.
///
/// The pages live in a [TopPageView] and every visited page stays mounted so
/// its state and navigation stack survive the switch. Compact layouts swipe
/// between top pages horizontally; Medium and wider layouts show a collapsed
/// [NavigationRail]. [transitions] turns top-level swipe and switch animations
/// off without affecting nested route transitions.
class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.currentIndex,
    required this.pages,
    required this.onDestinationSelected,
    required this.transitions,
    this.swipeEnabled = true,
    this.showBottomBar = true,
  });

  /// The index of the visible page, mirrored by the destination bar or rail.
  final int currentIndex;

  /// The top pages, one per destination, in destination order.
  final List<Widget> pages;

  /// Reports the destination index the user picked by tapping or swiping.
  final ValueChanged<int> onDestinationSelected;

  /// Whether top pages follow a swipe and animate when switched.
  final ReadonlySignal<bool> transitions;

  /// Whether a drag may change the page; callers disable it off top pages.
  final bool swipeEnabled;

  /// Whether the compact bottom [NavigationBar] is shown.
  final bool showBottomBar;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final List<(IconData, IconData, String)> destinations = [
      (Icons.home_outlined, Icons.home_rounded, l10n.navHome),
      (Icons.hub_outlined, Icons.hub_rounded, l10n.navNetworks),
      (Icons.bookmark_outline, Icons.bookmark_rounded, l10n.navBookmarks),
      (Icons.settings_outlined, Icons.settings_rounded, l10n.navSettings),
    ];
    final sizeClass = windowSizeClassOf(context);
    final bool useRail = sizeClass != WindowSizeClass.compact;
    // Only the paging area follows the switch: the destinations never change.
    final pageView = SignalBuilder(
      builder: (context) => TopPageView(
        currentIndex: currentIndex,
        pages: pages,
        swipeEnabled: swipeEnabled && !useRail,
        transitionsEnabled: transitions.value,
        onPageChanged: onDestinationSelected,
      ),
    );

    final surfaceContainer = Theme.of(context).colorScheme.surfaceContainer;
    return Scaffold(
      // Fill the window insets behind the rail's SafeArea so status and
      // gesture bars stay seamless instead of exposing the default surface.
      backgroundColor: useRail ? surfaceContainer : null,
      // The paging area keeps the same keyed slot in both layouts, so crossing
      // the breakpoint keeps the pages mounted.
      body: Row(
        children: [
          if (useRail)
            SafeArea(
              right: false,
              child: NavigationRail(
                backgroundColor: surfaceContainer,
                selectedIndex: currentIndex,
                onDestinationSelected: onDestinationSelected,
                extended: false,
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (final (icon, selectedIcon, label) in destinations)
                    NavigationRailDestination(
                      icon: Icon(icon),
                      selectedIcon: Icon(selectedIcon),
                      label: Text(label),
                    ),
                ],
              ),
            ),
          Expanded(key: const ValueKey('top-pages'), child: pageView),
        ],
      ),
      bottomNavigationBar: useRail || !showBottomBar
          ? null
          : NavigationBar(
              selectedIndex: currentIndex,
              onDestinationSelected: onDestinationSelected,
              destinations: [
                for (final (icon, selectedIcon, label) in destinations)
                  NavigationDestination(
                    icon: Icon(icon),
                    selectedIcon: Icon(selectedIcon),
                    label: label,
                  ),
              ],
            ),
    );
  }
}
