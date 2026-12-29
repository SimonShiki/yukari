import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:stream_channel/stream_channel.dart';

import '../environment.dart';
import 'table.dart';

/// Shared execution context passed to CLI commands.
final class CliContext {
  CliContext({
    required this.environmentBuilder,
    required this.out,
    required this.err,
    this.mcpChannel,
    Future<String> Function()? readSecretStdin,
  }) : readSecretStdin = readSecretStdin ?? _defaultReadSecretStdin;

  final YukariEnvironment Function(String? dataDir) environmentBuilder;
  final StringSink out;
  final StringSink err;
  final StreamChannel<String>? mcpChannel;
  final Future<String> Function() readSecretStdin;

  YukariEnvironment buildEnvironment(
    Command<int> command, {
    String? overrideDir,
  }) {
    final globalDataDir = command.globalResults?.option('data-dir');
    return environmentBuilder(overrideDir ?? globalDataDir);
  }

  bool isJson(Command<int> command) =>
      command.globalResults?.flag('json') ?? false;

  bool isQuiet(Command<int> command) =>
      command.globalResults?.flag('quiet') ?? false;

  void writeJson(Object? data) => out.writeln(encodeJsonOutput(data));
}

Future<String> _defaultReadSecretStdin() async {
  if (stdin.hasTerminal) {
    var changedEcho = false;
    try {
      stdin.echoMode = false;
      changedEcho = true;
    } catch (_) {
      // Unsupported terminal mode; continue reading.
    }
    try {
      return stdin.readLineSync(encoding: utf8) ?? '';
    } finally {
      if (changedEcho) {
        try {
          stdin.echoMode = true;
        } catch (_) {}
      }
    }
  }
  return stdin.transform(utf8.decoder).join();
}
