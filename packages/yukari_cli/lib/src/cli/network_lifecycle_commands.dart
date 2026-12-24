import 'package:args/command_runner.dart';

import '../errors.dart';
import '../use_cases/network_use_case.dart';
import 'context.dart';

final class NetworkStartCommand extends Command<int> {
  NetworkStartCommand(this._ctx);
  final CliContext _ctx;

  @override
  final String name = 'start';

  @override
  final String description = 'Start a saved network via the service.';

  @override
  String get invocation => '${super.invocation} <network>';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.length != 1) usageException('Expected exactly one <network>.');
    final resolved = await startNetwork(
      _ctx.buildEnvironment(this),
      rest.single,
    );
    if (_ctx.isJson(this)) {
      _ctx.writeJson({
        'ok': true,
        'action': 'start',
        'id': resolved.id,
        'networkName': resolved.network.networkName,
      });
    } else if (!_ctx.isQuiet(this)) {
      _ctx.out.writeln(
        'Started ${resolved.network.networkName} (${resolved.id}).',
      );
    }
    return CliExitCode.ok;
  }
}

final class NetworkStopCommand extends Command<int> {
  NetworkStopCommand(this._ctx) {
    argParser.addFlag(
      'all',
      negatable: false,
      help: 'Stop all currently running networks.',
    );
  }

  final CliContext _ctx;

  @override
  final String name = 'stop';

  @override
  final String description = 'Stop one or more running networks.';

  @override
  String get invocation => '${super.invocation} (<network...> | --all)';

  @override
  Future<int> run() async {
    final all = argResults!.flag('all');
    final rest = argResults!.rest;
    if (all && rest.isNotEmpty) {
      usageException('Pass either network names/IDs or --all, not both.');
    }
    if (!all && rest.isEmpty) {
      usageException('Expected at least one <network> or --all.');
    }
    final stopped = await stopNetworks(
      _ctx.buildEnvironment(this),
      queries: rest,
      all: all,
    );
    if (_ctx.isJson(this)) {
      _ctx.writeJson({'ok': true, 'action': 'stop', 'stoppedIds': stopped});
    } else if (!_ctx.isQuiet(this)) {
      if (stopped.isEmpty) {
        _ctx.out.writeln('No running networks to stop.');
      } else {
        _ctx.out.writeln('Stopped: ${stopped.join(', ')}.');
      }
    }
    return CliExitCode.ok;
  }
}

final class NetworkRestartCommand extends Command<int> {
  NetworkRestartCommand(this._ctx);
  final CliContext _ctx;

  @override
  final String name = 'restart';

  @override
  final String description = 'Restart a saved network via the service.';

  @override
  String get invocation => '${super.invocation} <network>';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.length != 1) usageException('Expected exactly one <network>.');
    final resolved = await restartNetwork(
      _ctx.buildEnvironment(this),
      rest.single,
    );
    if (_ctx.isJson(this)) {
      _ctx.writeJson({
        'ok': true,
        'action': 'restart',
        'id': resolved.id,
        'networkName': resolved.network.networkName,
      });
    } else if (!_ctx.isQuiet(this)) {
      _ctx.out.writeln(
        'Restarted ${resolved.network.networkName} (${resolved.id}).',
      );
    }
    return CliExitCode.ok;
  }
}
