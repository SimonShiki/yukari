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
  });

  final YukariEnvironment Function(String? dataDir) environmentBuilder;
  final StringSink out;
  final StringSink err;
  final StreamChannel<String>? mcpChannel;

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
