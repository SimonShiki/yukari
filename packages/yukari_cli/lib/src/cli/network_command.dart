import 'package:args/command_runner.dart';

import 'context.dart';
import 'network_lifecycle_commands.dart';
import 'network_read_commands.dart';
import 'network_write_commands.dart';

final class NetworkCommand extends Command<int> {
  NetworkCommand(CliContext ctx) {
    addSubcommand(NetworkListCommand(ctx));
    addSubcommand(NetworkInspectCommand(ctx));
    addSubcommand(NetworkPeersCommand(ctx));
    addSubcommand(NetworkStartCommand(ctx));
    addSubcommand(NetworkStopCommand(ctx));
    addSubcommand(NetworkRestartCommand(ctx));
    addSubcommand(NetworkCreateCommand(ctx));
    addSubcommand(NetworkUpdateCommand(ctx));
    addSubcommand(NetworkDeleteCommand(ctx));
  }

  @override
  final String name = 'network';

  @override
  final String description = 'Inspect, configure, and control Yukari networks.';
}
