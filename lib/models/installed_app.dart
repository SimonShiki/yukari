/// Metadata for an installed Android application shown in the app proxy picker.
final class InstalledApp {
  const InstalledApp({
    required this.packageName,
    required this.name,
    required this.isSystem,
    required this.installedAt,
    required this.updatedAt,
  });

  factory InstalledApp.fromMap(Map<Object?, Object?> map) => InstalledApp(
    packageName: map['packageName'] as String? ?? '',
    name: map['name'] as String? ?? '',
    isSystem: map['isSystem'] as bool? ?? false,
    installedAt: (map['installedAt'] as num?)?.toInt() ?? 0,
    updatedAt: (map['updatedAt'] as num?)?.toInt() ?? 0,
  );

  final String packageName;
  final String name;
  final bool isSystem;
  final int installedAt;
  final int updatedAt;
}

/// Sort criteria for the installed apps list.
enum AppSortBy { name, packageName, installDate, updateDate }
