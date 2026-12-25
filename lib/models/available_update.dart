import 'dart:ui' show Locale;

/// A newer official stable release announced by the Yukari website.
final class AvailableUpdate {
  const AvailableUpdate({
    required this.version,
    required this.pageUrlEn,
    required this.pageUrlZh,
    this.changelogMarkdown,
    this.changelogIsFallback = false,
  });

  final String version;
  final Uri pageUrlEn;
  final Uri pageUrlZh;
  final String? changelogMarkdown;
  final bool changelogIsFallback;

  /// Returns the localized official changelog page URL for [locale].
  Uri pageUrlFor(Locale locale) =>
      locale.languageCode == 'zh' ? pageUrlZh : pageUrlEn;

  /// Returns a copy with fetched changelog content attached.
  AvailableUpdate withChangelog({
    required String? markdown,
    required bool isFallback,
  }) => AvailableUpdate(
    version: version,
    pageUrlEn: pageUrlEn,
    pageUrlZh: pageUrlZh,
    changelogMarkdown: markdown,
    changelogIsFallback: isFallback,
  );
}
