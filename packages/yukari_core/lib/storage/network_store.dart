import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/network.dart';
import 'file_lock.dart';
import 'json_file.dart';
import 'private_file.dart';

/// Thrown when an optimistic concurrency check (`expectedUpdatedAt`) fails
/// because the saved network on disk was modified concurrently.
final class NetworkConflictException implements Exception {
  const NetworkConflictException({
    required this.networkId,
    required this.expectedUpdatedAt,
    required this.actualUpdatedAt,
  });

  final String networkId;
  final DateTime expectedUpdatedAt;
  final DateTime actualUpdatedAt;

  String get message =>
      'Network "$networkId" was modified concurrently '
      '(expected updatedAt ${expectedUpdatedAt.toUtc().toIso8601String()}, '
      'actual ${actualUpdatedAt.toUtc().toIso8601String()}). '
      'Reload and retry.';

  @override
  String toString() => message;
}

/// Saved networks in one JSON file, shared by the app, CLI, and the service.
///
/// The service opens the same file [readOnly] and loads it whenever it needs
/// the current networks. Writers coordinate via [lockFile] and [mutate], and
/// writes replace the file atomically so a reader never sees a half-written file.
final class NetworkStore {
  NetworkStore(this.file, {this.readOnly = false});

  /// The store kept in the data directory [dataDir].
  factory NetworkStore.inDirectory(String dataDir, {bool readOnly = false}) =>
      NetworkStore(File(p.join(dataDir, 'networks.json')), readOnly: readOnly);

  final File file;
  final bool readOnly;

  /// Companion lock file used to serialize concurrent writers across processes.
  File get lockFile => File('${file.path}.lock');

  /// Saved networks in display order; empty when nothing was saved yet.
  Future<Map<String, Network>> load() async {
    if (await FileSystemEntity.type(file.path, followLinks: false) ==
        FileSystemEntityType.notFound) {
      return {};
    }
    // A file written before saves were private stays readable by everyone
    // until its next save; the writer closes that now. The service, running
    // as root, leaves the user's file alone.
    if (!readOnly && !Platform.isWindows) restrictToOwner(file.path);
    final json = jsonDecode(await file.readAsString()) as Map<String, Object?>;
    return {
      for (final MapEntry(:key, :value) in json.entries)
        key: Network.fromJson(value as Map<String, dynamic>),
    };
  }

  /// Replaces the saved networks with [networks], keeping their order.
  Future<void> save(Map<String, Network> networks) async {
    if (readOnly) throw StateError('The network store is read-only');
    await withFileLock(lockFile, () => replaceWithJson(file, networks));
  }

  /// Atomically loads, transforms, and persists the saved networks under an
  /// exclusive cross-process file lock, returning both the updated map and
  /// [transform]'s result.
  Future<({Map<String, Network> networks, T value})> mutate<T>(
    FutureOr<T> Function(Map<String, Network> networks) transform,
  ) async {
    if (readOnly) throw StateError('The network store is read-only');
    return withFileLock(lockFile, () async {
      final current = await load();
      final value = await transform(current);
      await replaceWithJson(file, current);
      return (networks: current, value: value);
    });
  }
}
