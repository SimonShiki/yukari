import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'private_file.dart';

/// In-process mutex chains keyed by canonical lock-file path.
///
/// On POSIX, `fcntl` advisory locks are per-process and closing any file
/// descriptor on the same inode releases the lock for the whole process.
/// Serializing in-process callers ensures only one descriptor is open at a time.
final Map<String, Future<void>> _inProcessChains = <String, Future<void>>{};

/// Runs [action] while holding both an in-process mutex and an OS-level
/// exclusive file lock on [lockFile].
///
/// The lock file is intentionally kept on disk after release to avoid POSIX
/// inode-unlink races between concurrent processes.
Future<T> withFileLock<T>(
  File lockFile,
  Future<T> Function() action,
) async {
  final key = p.canonicalize(lockFile.path);
  final previous = _inProcessChains[key] ?? Future<void>.value();
  final gate = Completer<void>();
  final current = previous.then((_) => gate.future);
  _inProcessChains[key] = current;

  try {
    await previous;
    await lockFile.parent.create(recursive: true);
    final raf = await lockFile.open(mode: FileMode.append);
    try {
      if (!Platform.isWindows) {
        restrictToOwner(lockFile.path);
      }
      await raf.lock(FileLock.blockingExclusive);
      try {
        return await action();
      } finally {
        try {
          await raf.unlock();
        } catch (_) {
          // Closing the descriptor also releases the lock.
        }
      }
    } finally {
      await raf.close();
    }
  } finally {
    if (!gate.isCompleted) gate.complete();
    if (identical(_inProcessChains[key], current)) {
      _inProcessChains.remove(key);
    }
  }
}
