import 'dart:io';

import 'package:path/path.dart' as p;

/// The desktop application ID on Linux (`linux/CMakeLists.txt`).
const linuxApplicationId = 'top.simonshiki.yukari';

/// The legacy Linux executable / directory name (`path_provider_linux`).
const linuxLegacyDirectoryName = 'yukari';

/// The Windows company directory (`windows/runner/Runner.rc`).
const windowsCompanyName = 'top.simonshiki';

/// The Windows product directory (`windows/runner/Runner.rc`).
const windowsProductName = 'yukari';

/// Resolves the default user data directory that matches Flutter's
/// `getApplicationSupportDirectory()` without creating directories.
String resolveDefaultDataDir({
  Map<String, String>? environment,
  String? operatingSystem,
  bool Function(String path)? directoryExists,
}) {
  final env = environment ?? Platform.environment;
  final os = operatingSystem ?? Platform.operatingSystem;
  final exists = directoryExists ?? (path) => Directory(path).existsSync();

  switch (os) {
    case 'linux':
      final xdgDataHome = env['XDG_DATA_HOME'];
      final base = (xdgDataHome != null && xdgDataHome.isNotEmpty)
          ? xdgDataHome
          : p.posix.join(env['HOME'] ?? '', '.local', 'share');
      final primary = p.posix.join(base, linuxApplicationId);
      if (exists(primary)) return primary;
      final legacy = p.posix.join(base, linuxLegacyDirectoryName);
      if (exists(legacy)) return legacy;
      return primary;
    case 'windows':
      final appData = env['APPDATA'];
      final base = (appData != null && appData.isNotEmpty)
          ? appData
          : p.windows.join(env['USERPROFILE'] ?? '', 'AppData', 'Roaming');
      return p.windows.join(base, windowsCompanyName, windowsProductName);
    case 'macos':
      return p.posix.join(
        env['HOME'] ?? '',
        'Library',
        'Application Support',
        linuxApplicationId,
      );
    default:
      throw UnsupportedError(
        'No default data directory is defined for $os; pass --data-dir.',
      );
  }
}
