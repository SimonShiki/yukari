import 'dart:ui' show DisplayFeatureState, DisplayFeatureType, FontFeature;

import 'package:material_ui/material_ui.dart';

/// Material Design 3 window size classes based on available width in logical
/// pixels.
enum WindowSizeClass { compact, medium, expanded, large, extraLarge }

/// Resolves the MD3 [WindowSizeClass] for [width].
WindowSizeClass windowSizeClassForWidth(double width) {
  if (width < 600) return WindowSizeClass.compact;
  if (width < 840) return WindowSizeClass.medium;
  if (width < 1200) return WindowSizeClass.expanded;
  if (width < 1600) return WindowSizeClass.large;
  return WindowSizeClass.extraLarge;
}

/// Resolves the MD3 [WindowSizeClass] from the enclosing window width.
WindowSizeClass windowSizeClassOf(BuildContext context) =>
    windowSizeClassForWidth(MediaQuery.sizeOf(context).width);

/// Adaptive horizontal page margin matching the MD3 spacing system.
double pageMarginFor(double width) {
  if (width < 600) return 16;
  if (width < 840) return 24;
  return 32;
}

/// Shared corner radius tokens aligned with Material 3 Expressive shapes.
abstract final class AppRadii {
  static const double extraSmall = 4;
  static const double small = 8;
  static const double medium = 12;
  static const double large = 16;
  static const double largeIncreased = 20;
  static const double segmentOuter = 24;
  static const double extraLarge = 28;
}

/// Shared layout width constants across responsive pages and panes.
abstract final class AppLayout {
  static const double readableMaxWidth = 840;
  static const double widePaneBreakpoint = 840;
  static const double listPaneWidth = 380;
  static const double compactListPaneWidth = 360;
}

/// Font feature list enabling tabular figures for live-updating numeric metrics.
const List<FontFeature> tabularFigures = [FontFeature.tabularFigures()];

/// Returns the vertical hinge or half-opened fold bounds separating left and
/// right panes on a foldable display, or null when none divides the window.
Rect? verticalHingeBoundsOf(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  for (final feature in MediaQuery.displayFeaturesOf(context)) {
    final bounds = feature.bounds;
    final isVertical = bounds.height > bounds.width;
    final isSeparating =
        feature.type == DisplayFeatureType.hinge ||
        feature.state == DisplayFeatureState.postureHalfOpened;
    if (isVertical && isSeparating && bounds.left > 0 && bounds.right < width) {
      return bounds;
    }
  }
  return null;
}
