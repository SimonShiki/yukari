import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:m3e_core/m3e_core.dart';

import 'package:yukari_core/models/theme.dart';

/// The colour [palette] seeds the app's colour scheme with.
extension ThemePaletteSeed on ThemePalette {
  Color get seedColor => switch (this) {
    ThemePalette.deepPurple => Colors.deepPurple,
    ThemePalette.blue => Colors.blue,
    ThemePalette.teal => Colors.teal,
    ThemePalette.green => Colors.green,
    ThemePalette.amber => Colors.amber,
    ThemePalette.orange => Colors.orange,
    ThemePalette.pink => Colors.pink,
    ThemePalette.red => Colors.red,
  };
}

/// The [ThemeMode] that applies [preference].
ThemeMode themeModeFor(ThemePreference preference) => switch (preference) {
  ThemePreference.system => ThemeMode.system,
  ThemePreference.light => ThemeMode.light,
  ThemePreference.dark || ThemePreference.oled => ThemeMode.dark,
};

// See https://github.com/flutter/flutter/issues/103811
const _windowsFontFamily = 'Segoe UI';
const _windowsFontFallback = <String>[
  'Microsoft YaHei UI',
  'Microsoft YaHei',
  'Segoe UI Symbol',
];

/// The fixed font set [platform] renders with, or null to keep Flutter's
/// default.
({String family, List<String> fallback})? _fontStackFor(
  TargetPlatform platform,
) => switch (platform) {
  TargetPlatform.windows => (
    family: _windowsFontFamily,
    fallback: _windowsFontFallback,
  ),
  _ => null,
};

/// Builds the colour scheme the app draws [brightness] with.
///
/// With [useSystemColor] on and a [systemScheme] for [brightness], the whole
/// scheme is the platform's, text colours included, unless [contrastLevel] is
/// elevated. Otherwise [palette] and [variant] generate it.
/// [ThemePreference.oled] darkens the dark scheme's surfaces to black.
ColorScheme buildColorScheme({
  required Brightness brightness,
  required ThemePreference mode,
  required ThemePalette palette,
  required M3EColorVariant variant,
  required bool useSystemColor,
  ColorScheme? systemScheme,
  double contrastLevel = 0.0,
}) {
  final ColorScheme scheme;
  if (contrastLevel == 0.0 && useSystemColor && systemScheme != null) {
    scheme = systemScheme;
  } else {
    final seed = useSystemColor && systemScheme != null
        ? systemScheme.primary
        : palette.seedColor;
    scheme = M3EColorScheme.generate(
      seedColor: seed,
      brightness: brightness,
      contrastLevel: contrastLevel,
      variant: variant,
    );
  }
  return mode == ThemePreference.oled && brightness == Brightness.dark
      ? _oledSurfaces(scheme)
      : scheme;
}

final _switchThumbIcon = WidgetStateProperty<Icon>.fromMap({
  WidgetState.selected: const Icon(Icons.check_rounded),
  WidgetState.any: const Icon(Icons.close_rounded),
});

/// Builds the app's theme for [brightness] from a set of theme settings.
///
/// Pass the platform's dynamic scheme for [brightness] as [systemScheme].
ThemeData buildTheme({
  required Brightness brightness,
  required ThemePreference mode,
  required ThemePalette palette,
  required M3EColorVariant variant,
  required bool useSystemColor,
  ColorScheme? systemScheme,
  double contrastLevel = 0.0,
}) {
  final fonts = _fontStackFor(defaultTargetPlatform);
  return ThemeData(
    useMaterial3: true,
    colorScheme: buildColorScheme(
      brightness: brightness,
      mode: mode,
      palette: palette,
      variant: variant,
      useSystemColor: useSystemColor,
      systemScheme: systemScheme,
      contrastLevel: contrastLevel,
    ),
    switchTheme: SwitchThemeData(thumbIcon: _switchThumbIcon),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
    searchBarTheme: const SearchBarThemeData(
      elevation: WidgetStatePropertyAll<double>(0),
    ),
    fontFamily: fonts?.family,
    fontFamilyFallback: fonts?.fallback,
  );
}

/// The dark scheme's surface ramp, stepped from pure black for OLED panels.
ColorScheme _oledSurfaces(ColorScheme scheme) => scheme.copyWith(
  surface: Colors.black,
  surfaceDim: Colors.black,
  surfaceContainerLowest: Colors.black,
  surfaceContainerLow: const Color(0xFF0A0A0A),
  surfaceContainer: const Color(0xFF121212),
  surfaceContainerHigh: const Color(0xFF1A1A1A),
  surfaceContainerHighest: const Color(0xFF222222),
);
