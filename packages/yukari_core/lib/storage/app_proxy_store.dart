import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/app_proxy.dart';
import 'json_file.dart';
import 'private_file.dart';

/// Saved Android per-app proxy configuration in one JSON file, shared by the
/// app and the background service.
final class AppProxyStore {
  AppProxyStore(this.file, {this.readOnly = false});

  /// The store kept in the data directory [dataDir].
  factory AppProxyStore.inDirectory(String dataDir, {bool readOnly = false}) =>
      AppProxyStore(
        File(p.join(dataDir, 'app_proxy.json')),
        readOnly: readOnly,
      );

  final File file;
  final bool readOnly;

  /// Loads the saved configuration, or returns the default [AppProxyConfig]
  /// when nothing has been saved yet.
  Future<AppProxyConfig> load() async {
    if (!await file.exists()) return const AppProxyConfig();
    if (!readOnly && !Platform.isWindows) restrictToOwner(file.path);
    final json = jsonDecode(await file.readAsString()) as Map<String, Object?>;
    return AppProxyConfig.fromJson(json);
  }

  /// Replaces the saved configuration atomically.
  Future<void> save(AppProxyConfig config) async {
    if (readOnly) throw StateError('The app proxy store is read-only');
    await replaceWithJson(file, config);
  }
}
