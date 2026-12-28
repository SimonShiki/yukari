import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../l10n/l10n.dart';
import '../../utils/design_tokens.dart';
import 'app_shell_scope.dart';
import 'top_page_view.dart';

export 'app_shell_scope.dart';

/// The shell that hosts the top pages and the destination bar or rail.
///
/// The pages live in a [TopPageView] and every visited page stays mounted so
/// its state and navigation stack survive the switch. Compact layouts swipe
/// between top pages horizontally; Medium and wider layouts show a collapsed
/// [NavigationRail]. [transitions] turns top-level swipe and switch animations
/// off without affecting nested route transitions.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.currentIndex,
    required this.pages,
    required this.onDestinationSelected,
    required this.transitions,
    this.swipeEnabled = true,
    this.showBottomBar = true,
    this.padPagesForBottomBar = true,
  });

  /// Fixed height of the compact bottom [NavigationBar].
  static const double bottomBarHeight = 80.0;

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

  /// Whether to apply [ShellBottomBarPadding] around the entire paging area.
  ///
  /// The router disables this and wraps only top-level pages so nested routes
  /// receive unmodified system insets.
  final bool padPagesForBottomBar;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _barController = AnimationController(
    vsync: this,
    value: widget.showBottomBar ? 1.0 : 0.0,
    duration: const Duration(milliseconds: 300),
    reverseDuration: const Duration(milliseconds: 200),
  );
  late final CurvedAnimation _barVisibility = CurvedAnimation(
    parent: _barController,
    curve: Easing.emphasizedDecelerate,
    reverseCurve: Easing.emphasizedAccelerate,
  );

  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.showBottomBar != oldWidget.showBottomBar) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _barController.value = widget.showBottomBar ? 1.0 : 0.0;
      } else {
        widget.showBottomBar
            ? _barController.forward()
            : _barController.reverse();
      }
    }
  }

  @override
  void dispose() {
    _barVisibility.dispose();
    _barController.dispose();
    super.dispose();
  }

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
        currentIndex: widget.currentIndex,
        pages: widget.pages,
        swipeEnabled: widget.swipeEnabled && !useRail,
        transitionsEnabled: widget.transitions.value,
        onPageChanged: widget.onDestinationSelected,
      ),
    );
    final surfaceContainer = Theme.of(context).colorScheme.surfaceContainer;
    final row = Row(
      children: [
        if (useRail)
          SafeArea(
            right: false,
            child: NavigationRail(
              backgroundColor: surfaceContainer,
              selectedIndex: widget.currentIndex,
              onDestinationSelected: widget.onDestinationSelected,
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
        Expanded(
          key: const ValueKey('top-pages'),
          child: widget.padPagesForBottomBar
              ? ShellBottomBarPadding(child: pageView)
              : pageView,
        ),
      ],
    );

    return Scaffold(
      // Fill the window insets behind the rail's SafeArea so status and
      // gesture bars stay seamless instead of exposing the default surface.
      backgroundColor: useRail ? surfaceContainer : null,
      // Keep the overlaid NavigationBar pinned under the keyboard; inner pages
      // handle resizing for view insets themselves.
      resizeToAvoidBottomInset: false,
      body: AppShellScope(
        bottomBarHeight: useRail ? 0.0 : AppShell.bottomBarHeight,
        chromeVisibility: _barVisibility,
        child: Stack(
          children: [
            row,
            if (!useRail)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: AnimatedBuilder(
                  animation: _barVisibility,
                  builder: (context, _) {
                    if (!widget.showBottomBar && _barController.isDismissed) {
                      return const SizedBox.shrink();
                    }
                    final t = _barVisibility.value.clamp(0.0, 1.0);
                    return IgnorePointer(
                      ignoring: !widget.showBottomBar,
                      child: ExcludeSemantics(
                        excluding: !widget.showBottomBar,
                        child: ClipRect(
                          child: FractionalTranslation(
                            translation: Offset(0, 1 - t),
                            child: MediaQuery.removePadding(
                              context: context,
                              removeTop: true,
                              child: NavigationBar(
                                height: AppShell.bottomBarHeight,
                                maintainBottomViewPadding: true,
                                selectedIndex: widget.currentIndex,
                                onDestinationSelected:
                                    widget.onDestinationSelected,
                                destinations: [
                                  for (final (icon, selectedIcon, label)
                                      in destinations)
                                    NavigationDestination(
                                      icon: Icon(icon),
                                      selectedIcon: Icon(selectedIcon),
                                      label: label,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
