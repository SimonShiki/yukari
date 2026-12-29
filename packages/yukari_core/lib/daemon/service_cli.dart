import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../backend/security_windows.dart';
import '../backend/system/system_service.dart';
import 'service_runner.dart';

/// Runs the service command line and returns the exit code.
Future<int> runServiceCli(List<String> arguments) async {
  final runner =
      CommandRunner<void>(
          'yukari-service',
          'The Yukari background service, which runs networks with full '
              'privileges.',
        )
        ..addCommand(
          _Command(
            'run',
            'Run the service in the foreground, as the OS service manager does.',
            (command) => runService(
              dataDir: command.dataDir,
              ownerUid: command.ownerUid,
              ownerSid: command.ownerSid,
            ),
            servesNetworks: true,
          ),
        )
        ..addCommand(
          _Command(
            'install',
            'Register the service to start on boot, then start it.',
            _install,
            servesNetworks: true,
          ),
        )
        ..addCommand(
          _Command(
            'uninstall',
            'Stop the service and remove its registration.',
            (_) => _system.uninstall(),
          ),
        )
        ..addCommand(
          _Command(
            'start',
            'Start the installed service.',
            (_) => _system.start(),
          ),
        )
        ..addCommand(
          _Command(
            'stop',
            'Stop the installed service.',
            (_) => _system.stop(),
          ),
        )
        ..addCommand(
          _Command(
            'status',
            'Print whether the service is installed and running.',
            (_) async => stdout.writeln((await _system.state()).name),
          ),
        );
  try {
    await runner.run(arguments);
    return 0;
  } on UsageException catch (error) {
    stderr.writeln(error);
    return 64;
  } catch (error) {
    stderr.writeln(error);
    return 1;
  }
}

final _controlChars = RegExp(r'[\x00-\x1F\x7F]');
final _unsignedInt = RegExp(r'^\d+$');

/// Validates and returns a clean, normalized absolute directory path for
/// `--data-dir`. Throws [ArgumentError] on empty paths, control characters
/// (including CR/LF/NUL), filesystem roots, or paths pointing to an existing
/// regular file.
String normalizeServiceDataDir(String raw) {
  if (raw.trim().isEmpty) {
    throw ArgumentError.value(raw, 'dataDir', 'Must not be empty');
  }
  if (_controlChars.hasMatch(raw)) {
    throw ArgumentError.value(
      raw,
      'dataDir',
      'Must not contain control characters',
    );
  }
  final normalized = p.normalize(p.absolute(raw));
  if (p.rootPrefix(normalized) == normalized) {
    throw ArgumentError.value(raw, 'dataDir', 'Must not be a filesystem root');
  }
  if (FileSystemEntity.typeSync(normalized, followLinks: false) ==
      FileSystemEntityType.file) {
    throw ArgumentError.value(
      raw,
      'dataDir',
      'Must be a directory path, not an existing file',
    );
  }
  return normalized;
}

/// Registers the service from the copy [SystemService.prepare] answers, so the
/// registration never points into the app's own files.
Future<void> _install(_Command command) async {
  final dataDir = command.dataDir;
  final ownerUid = command.ownerUid;
  final ownerSid = command.ownerSid;
  final executable = await _system.prepare(Platform.resolvedExecutable);
  await _system.install(executable, [
    'run',
    '--data-dir',
    dataDir,
    if (ownerUid != null) ...['--owner-uid', '$ownerUid'],
    if (ownerSid != null) ...['--owner-sid', ownerSid],
  ]);
}

final class _Command extends Command<void> {
  _Command(
    this.name,
    this.description,
    this._action, {
    bool servesNetworks = false,
  }) {
    if (!servesNetworks) return;
    argParser
      ..addOption(
        'data-dir',
        help: "Required. The app's data directory, holding networks.json.",
      )
      ..addOption(
        'owner-uid',
        help: 'The user allowed to control the service (Linux and Android).',
      )
      ..addOption(
        'owner-sid',
        help: 'The user allowed to control the service (Windows only).',
      );
  }

  @override
  final String name;

  @override
  final String description;

  final Future<void> Function(_Command command) _action;

  String get dataDir {
    final raw =
        argResults!.option('data-dir') ?? usageException('Missing --data-dir');
    try {
      return normalizeServiceDataDir(raw);
    } on ArgumentError catch (error) {
      usageException('Bad --data-dir: ${error.message}');
    }
  }

  int? get ownerUid => switch (argResults!.option('owner-uid')) {
    null => null,
    final uid when _unsignedInt.hasMatch(uid) => switch (int.tryParse(uid)) {
      final parsed? when parsed >= 0 && parsed <= 0xFFFFFFFE => parsed,
      _ => usageException('Bad --owner-uid: $uid'),
    },
    final uid => usageException('Bad --owner-uid: $uid'),
  };

  String? get ownerSid => switch (argResults!.option('owner-sid')) {
    null => null,
    final sid when sidPattern.hasMatch(sid) => sid,
    final sid => usageException('Bad --owner-sid: $sid'),
  };

  @override
  Future<void> run() => _action(this);
}

SystemService get _system =>
    SystemService.current ??
    (throw UnsupportedError('No supported service manager was found'));
