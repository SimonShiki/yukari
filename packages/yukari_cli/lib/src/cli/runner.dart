import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:yukari_core/backend/service_backend.dart';
import 'package:yukari_core/storage/network_store.dart';
import 'package:yukari_core/views/network_resolver.dart';

import '../environment.dart';
import '../errors.dart';
import 'config_commands.dart';
import 'context.dart';
import 'diagnose_command.dart';
import 'mcp_command.dart';
import 'network_command.dart';
import 'status_command.dart';
import 'table.dart';

/// Runs the `yukari-cli` command line and returns the POSIX exit code.
Future<int> runYukariCli(
  List<String> args, {
  YukariEnvironment Function(String? dataDir)? environmentBuilder,
  StringSink? out,
  StringSink? err,
  StreamChannel<String>? mcpChannel,
}) async {
  final outSink = out ?? stdout;
  final errSink = err ?? stderr;
  final context = CliContext(
    environmentBuilder:
        environmentBuilder ?? (dataDir) => YukariEnvironment(dataDir: dataDir),
    out: outSink,
    err: errSink,
    mcpChannel: mcpChannel,
  );

  final runner =
      CommandRunner<int>(
          'yukari-cli',
          'User-space CLI and MCP server for Yukari.',
        )
        ..argParser.addOption(
          'data-dir',
          help: 'Path to the Yukari data directory holding networks.json.',
        )
        ..argParser.addFlag(
          'json',
          negatable: false,
          help: 'Format command output as JSON.',
        )
        ..argParser.addFlag(
          'quiet',
          abbr: 'q',
          negatable: false,
          help: 'Suppress non-essential human-readable output.',
        )
        ..addCommand(StatusCommand(context))
        ..addCommand(NetworkCommand(context))
        ..addCommand(ConfigCommand(context))
        ..addCommand(DiagnoseCommand(context))
        ..addCommand(McpCommand(context));

  final jsonMode = args.contains('--json');
  try {
    final code = await runner.run(args);
    return code ?? CliExitCode.ok;
  } on UsageException catch (error) {
    errSink
      ..writeln(error.message)
      ..writeln(error.usage);
    return CliExitCode.usageError;
  } on ServiceUnavailableException catch (error) {
    _reportError(error, jsonMode: jsonMode, out: outSink, err: errSink);
    return CliExitCode.serviceUnavailable;
  } on NetworkResolutionException catch (error) {
    _reportError(error, jsonMode: jsonMode, out: outSink, err: errSink);
    return CliExitCode.validationError;
  } on NetworkConflictException catch (error) {
    _reportError(error, jsonMode: jsonMode, out: outSink, err: errSink);
    return CliExitCode.validationError;
  } on ConfigValidationFailureException catch (error) {
    _reportError(error, jsonMode: jsonMode, out: outSink, err: errSink);
    return CliExitCode.validationError;
  } on PolicyViolationException catch (error) {
    _reportError(error, jsonMode: jsonMode, out: outSink, err: errSink);
    return CliExitCode.validationError;
  } on ConfigInputException catch (error) {
    _reportError(error, jsonMode: jsonMode, out: outSink, err: errSink);
    return CliExitCode.validationError;
  } catch (error) {
    _reportError(error, jsonMode: jsonMode, out: outSink, err: errSink);
    return CliExitCode.runtimeError;
  }
}

void _reportError(
  Object error, {
  required bool jsonMode,
  required StringSink out,
  required StringSink err,
}) {
  if (jsonMode) {
    out.writeln(encodeJsonOutput(errorPayload(error)));
  } else {
    err.writeln(error);
  }
}
