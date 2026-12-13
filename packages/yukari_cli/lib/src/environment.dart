import 'dart:io';

import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/backend/ipc/ipc_client.dart';
import 'package:yukari_core/backend/ipc/ipc_endpoint.dart';
import 'package:yukari_core/backend/service_backend.dart';
import 'package:yukari_core/diagnostics/stun_probe.dart' as stun;
import 'package:yukari_core/storage/app_data_dir.dart';
import 'package:yukari_core/storage/network_store.dart';

/// Dependency-injected runtime environment for CLI commands and MCP tools.
final class YukariEnvironment {
  YukariEnvironment({
    String? dataDir,
    NetworkStore Function(String dataDir)? openStore,
    NetworkStore Function(String dataDir)? openWritableStore,
    NetworkBackend Function(String dataDir)? createBackend,
    Future<int?> Function(String dataDir)? readServiceVersion,
    Future<stun.NatProbe> Function()? probeNat,
    void Function(String line)? logError,
  }) : dataDir = dataDir ?? resolveDefaultDataDir(),
       openStore = openStore ?? _defaultReadOnlyStore,
       openWritableStore = openWritableStore ?? _defaultWritableStore,
       createBackend = createBackend ?? _defaultBackend,
       readServiceVersion = readServiceVersion ?? _defaultReadServiceVersion,
       probeNat = probeNat ?? stun.probeNat,
       logError = logError ?? stderr.writeln;

  final String dataDir;
  final NetworkStore Function(String dataDir) openStore;
  final NetworkStore Function(String dataDir) openWritableStore;
  final NetworkBackend Function(String dataDir) createBackend;
  final Future<int?> Function(String dataDir) readServiceVersion;
  final Future<stun.NatProbe> Function() probeNat;
  final void Function(String line) logError;

  /// Read-only store for all non-mutating CLI and MCP operations.
  NetworkStore store() => openStore(dataDir);

  /// Writable store for V2 configuration mutations (serialized via lockfile).
  NetworkStore writableStore() => openWritableStore(dataDir);

  /// Opens a [NetworkBackend], runs [action], and always disposes the backend.
  Future<T> withBackend<T>(
    Future<T> Function(NetworkBackend backend) action,
  ) async {
    final backend = createBackend(dataDir);
    try {
      return await action(backend);
    } finally {
      await backend.dispose();
    }
  }

  static NetworkStore _defaultReadOnlyStore(String dataDir) =>
      NetworkStore.inDirectory(dataDir, readOnly: true);

  static NetworkStore _defaultWritableStore(String dataDir) =>
      NetworkStore.inDirectory(dataDir, readOnly: false);

  static NetworkBackend _defaultBackend(String dataDir) =>
      ServiceBackend(() => IpcEndpoint.locate(dataDir), autoConnect: false);

  static Future<int?> _defaultReadServiceVersion(String dataDir) async {
    try {
      return await runningServiceVersion(await IpcEndpoint.locate(dataDir));
    } catch (_) {
      return null;
    }
  }
}
