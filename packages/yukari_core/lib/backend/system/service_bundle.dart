import 'dart:ffi';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Replaces [root] with a copy of the bundle around [executable], and returns
/// the copy of [executable] to register with the OS.
///
/// The service runs with full privileges, so it must run from where only
/// administrators write, never from the app's own files: a development build,
/// an unpacked archive or an AppImage lives where its user writes, and
/// whoever replaces the file the OS starts gains those privileges.
///
/// [executable] is the app's `service/bin/yukari_service`; the service finds
/// its native libraries in the `lib` directory beside that `bin`, so the copy
/// keeps the same layout. With [requiredLibrary], staging fails unless at least
/// one top-level entry in `lib` satisfies it.
Future<String> stageBundle(
  String executable,
  String root, {
  bool Function(String name)? requiredLibrary,
}) async {
  final bin = File(executable).parent;
  final lib = Directory(p.join(bin.parent.path, 'lib'));
  // Copies keep their source's mode, less the umask, so no copy is left
  // writable to others whatever the caller's umask or the source's mode.
  final previous = Platform.isWindows ? null : _umask(0x12 /* 022 */);
  try {
    final directory = Directory(root);
    if (await directory.exists()) await directory.delete(recursive: true);
    await directory.create(recursive: true);
    await _copyInto(bin, Directory(p.join(root, 'bin')));
    final hasLibrary = await lib.exists()
        ? await _copyInto(
            lib,
            Directory(p.join(root, 'lib')),
            required: requiredLibrary,
          )
        : requiredLibrary == null;
    // A service without its library fails only once asked to start a network.
    if (!hasLibrary) {
      throw FileSystemException('No service library to stage', lib.path);
    }
  } finally {
    if (previous != null) _umask(previous);
  }
  return p.join(root, 'bin', p.basename(executable));
}

/// Removes the copy [stageBundle] made at [root], if there is one.
Future<void> removeBundle(String root) async {
  final directory = Directory(root);
  if (await directory.exists()) await directory.delete(recursive: true);
}

int _umask(int mask) => DynamicLibrary.process()
    .lookupFunction<Uint32 Function(Uint32), int Function(int)>('umask')(mask);

/// Copies every file of [source] into [target], keeping the layout. With
/// [required], answers whether any copied top-level entry satisfies it;
/// otherwise answers `true`.
Future<bool> _copyInto(
  Directory source,
  Directory target, {
  bool Function(String name)? required,
}) async {
  await target.create(recursive: true);
  var found = required == null;
  await for (final entry in source.list(recursive: true)) {
    final relative = p.relative(entry.path, from: source.path);
    final destination = p.join(target.path, relative);
    if (entry is Directory) {
      await Directory(destination).create(recursive: true);
    } else if (entry is File) {
      await entry.copy(destination);
      if (required != null && required(p.split(relative).first)) {
        found = true;
      }
    }
  }
  return found;
}
