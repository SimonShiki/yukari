import 'package:args/command_runner.dart';

import '../errors.dart';
import '../use_cases/status_use_case.dart';
import 'context.dart';
import 'table.dart';

final class StatusCommand extends Command<int> {
  StatusCommand(this._ctx);

  final CliContext _ctx;

  @override
  final String name = 'status';

  @override
  final String description =
      'Show background service reachability, version, and saved networks.';

  @override
  Future<int> run() async {
    if (argResults!.rest.isNotEmpty) {
      usageException('Unexpected arguments: ${argResults!.rest.join(' ')}');
    }
    final env = _ctx.buildEnvironment(this);
    final status = await getStatus(env);
    if (_ctx.isJson(this)) {
      _ctx.writeJson(status.toJson());
    } else if (!_ctx.isQuiet(this)) {
      _ctx.out.writeln(
        formatKeyValues([
          ('Service', status.reachable ? 'reachable' : 'unavailable'),
          ('Service version', status.serviceVersion),
          ('Expected version', status.expectedServiceVersion),
          ('Data directory', status.dataDir),
          ('Saved networks', status.savedNetworkCount),
          ('Running instances', status.runningInstanceCount),
          ('Failed instances', status.failedInstanceCount),
          if (status.error != null) ('Error', status.error),
        ]),
      );
      if (status.networks.isNotEmpty) {
        _ctx.out.writeln('');
        _ctx.out.writeln(
          formatTable(
            const ['ID', 'NAME', 'STATUS', 'MEMBERS', 'AUTOSTART', 'SECRET'],
            [
              for (final n in status.networks)
                [
                  n.id,
                  n.networkName,
                  n.status,
                  '${n.memberCount}',
                  '${n.autoStart}',
                  '${n.hasSecret}',
                ],
            ],
          ),
        );
      }
    } else if (!status.reachable && status.error != null) {
      _ctx.err.writeln(status.error);
    }
    return status.reachable ? CliExitCode.ok : CliExitCode.serviceUnavailable;
  }
}
