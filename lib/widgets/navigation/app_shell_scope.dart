import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Exposes the compact bottom navigation bar's reserved height and animated
/// visibility to pages hosted inside `AppShell`.
class AppShellScope extends InheritedWidget {
  const AppShellScope({
    super.key,
    required this.bottomBarHeight,
    required this.chromeVisibility,
    required super.child,
  });

  /// Height reserved for the compact bottom bar, or `0.0` when using a rail.
  final double bottomBarHeight;

  /// Animated visibility for compact shell chrome (`0.0` hidden, `1.0` shown).
  final Animation<double> chromeVisibility;

  static double bottomBarHeightOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<AppShellScope>()
          ?.bottomBarHeight ??
      0.0;

  static Animation<double> chromeVisibilityOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<AppShellScope>()
          ?.chromeVisibility ??
      kAlwaysCompleteAnimation;

  @override
  bool updateShouldNotify(AppShellScope oldWidget) =>
      bottomBarHeight != oldWidget.bottomBarHeight ||
      chromeVisibility != oldWidget.chromeVisibility;
}

/// Adds the compact bottom bar height to descendant `MediaQuery` bottom
/// padding while preserving Flutter's `padding = max(0, viewPadding - viewInsets)`
/// invariant when the software keyboard opens.
class ShellBottomBarPadding extends StatelessWidget {
  const ShellBottomBarPadding({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final barHeight = AppShellScope.bottomBarHeightOf(context);
    final data = MediaQuery.of(context);
    // Always keep the MediaQuery wrapper in the tree so crossing the compact/rail
    // breakpoint never changes tree depth or remounts TopPageView.
    if (barHeight <= 0) return MediaQuery(data: data, child: child);
    final bottomViewPadding = data.viewPadding.bottom + barHeight;
    final bottomPadding = math.max(
      0.0,
      bottomViewPadding - data.viewInsets.bottom,
    );
    return MediaQuery(
      data: data.copyWith(
        viewPadding: data.viewPadding.copyWith(bottom: bottomViewPadding),
        padding: data.padding.copyWith(bottom: bottomPadding),
      ),
      child: child,
    );
  }
}

/// Fades and scales a top-level mobile FAB alongside the shell's bottom bar.
class ShellFabTransition extends StatelessWidget {
  const ShellFabTransition({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final visibility = AppShellScope.chromeVisibilityOf(context);
    return AnimatedBuilder(
      animation: visibility,
      child: child,
      builder: (context, child) {
        final t = visibility.value.clamp(0.0, 1.0);
        return IgnorePointer(
          ignoring: t < 0.5,
          child: Opacity(
            opacity: t,
            child: Transform.scale(scale: 0.8 + 0.2 * t, child: child),
          ),
        );
      },
    );
  }
}
