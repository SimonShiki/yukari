/// Which Android apps are routed through Yukari's tunnel.
enum AppProxyMode { all, allow, deny }

/// Per-app proxy selection persisted for Android App and Service modes.
///
/// Allow and deny modes keep separate package lists so switching between modes
/// preserves each list.
final class AppProxyConfig {
  const AppProxyConfig({
    this.mode = AppProxyMode.all,
    this.allowPackages = const [],
    this.denyPackages = const [],
  });

  factory AppProxyConfig.normalized({
    AppProxyMode mode = AppProxyMode.all,
    Iterable<String> allowPackages = const [],
    Iterable<String> denyPackages = const [],
  }) => AppProxyConfig(
    mode: mode,
    allowPackages: _normalizePackages(allowPackages),
    denyPackages: _normalizePackages(denyPackages),
  );

  factory AppProxyConfig.fromJson(Map<String, Object?> json) =>
      AppProxyConfig.normalized(
        mode: AppProxyMode.values.asNameMap()[json['mode']] ?? AppProxyMode.all,
        allowPackages: _stringList(json['allow']),
        denyPackages: _stringList(json['deny']),
      );

  final AppProxyMode mode;
  final List<String> allowPackages;
  final List<String> denyPackages;

  /// The active package list for [mode], or empty when [mode] is [AppProxyMode.all].
  List<String> get activePackages => switch (mode) {
    AppProxyMode.all => const [],
    AppProxyMode.allow => allowPackages,
    AppProxyMode.deny => denyPackages,
  };

  AppProxyConfig copyWith({
    AppProxyMode? mode,
    Iterable<String>? allowPackages,
    Iterable<String>? denyPackages,
  }) => AppProxyConfig.normalized(
    mode: mode ?? this.mode,
    allowPackages: allowPackages ?? this.allowPackages,
    denyPackages: denyPackages ?? this.denyPackages,
  );

  /// Toggles [packageName] in the list belonging to [mode].
  ///
  /// Returns `this` unchanged when [mode] is [AppProxyMode.all] or
  /// [packageName] is blank.
  AppProxyConfig togglePackage(String packageName) {
    final normalized = packageName.trim();
    if (normalized.isEmpty || mode == AppProxyMode.all) return this;
    final current = mode == AppProxyMode.allow ? allowPackages : denyPackages;
    final next = Set<String>.of(current);
    if (!next.add(normalized)) {
      next.remove(normalized);
    }
    return mode == AppProxyMode.allow
        ? copyWith(allowPackages: next)
        : copyWith(denyPackages: next);
  }

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'allow': allowPackages,
    'deny': denyPackages,
  };

  @override
  bool operator ==(Object other) =>
      other is AppProxyConfig &&
      other.mode == mode &&
      _listEquals(other.allowPackages, allowPackages) &&
      _listEquals(other.denyPackages, denyPackages);

  @override
  int get hashCode => Object.hash(
    mode,
    Object.hashAll(allowPackages),
    Object.hashAll(denyPackages),
  );
}

bool _listEquals(List<String> a, List<String> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

List<String> _normalizePackages(Iterable<String> packages) {
  final unique = <String>{};
  for (final pkg in packages) {
    final trimmed = pkg.trim();
    if (trimmed.isNotEmpty) unique.add(trimmed);
  }
  final sorted = unique.toList()..sort();
  return List<String>.unmodifiable(sorted);
}

List<String> _stringList(Object? value) => value is List
    ? [for (final item in value) if (item is String) item]
    : const [];
