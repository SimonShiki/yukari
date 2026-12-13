import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dart_mcp/stdio.dart';

import '../errors.dart';
import '../mcp/yukari_mcp_server.dart';
import 'context.dart';

final class McpCommand extends Command<int> {
  McpCommand(this._ctx) {
    argParser
      ..addFlag(
        'allow-write',
        negatable: false,
        help:
            'Enable lifecycle and configuration write tools '
            '(start/stop/restart/create/update/delete).',
      )
      ..addOption(
        'data-dir',
        help: 'Override the Yukari application data directory.',
      );
  }

  final CliContext _ctx;

  @override
  final String name = 'mcp';

  @override
  final String description = 'Run the Yukari MCP server over stdio.';

  @override
  Future<int> run() async {
    if (argResults!.rest.isNotEmpty) {
      usageException('Unexpected arguments: ${argResults!.rest.join(' ')}');
    }
    final env = _ctx.buildEnvironment(
      this,
      overrideDir: argResults!.option('data-dir'),
    );
    final channel =
        _ctx.mcpChannel ?? stdioChannel(input: stdin, output: stdout);
    final server = YukariMcpServer.fromStreamChannel(
      channel,
      environment: env,
      allowWrite: argResults!.flag('allow-write'),
    );
    await server.done;
    return CliExitCode.ok;
  }
}
