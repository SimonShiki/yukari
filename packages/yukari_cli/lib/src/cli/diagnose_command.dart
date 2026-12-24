import 'package:args/command_runner.dart';

import '../errors.dart';
import '../use_cases/diagnose_use_case.dart';
import 'context.dart';
import 'table.dart';

final class DiagnoseCommand extends Command<int> {
  DiagnoseCommand(this._ctx) {
    argParser.addFlag(
      'probe-nat',
      negatable: false,
      help: 'Run a live STUN NAT probe against external STUN servers.',
    );
  }

  final CliContext _ctx;

  @override
  final String name = 'diagnose';

  @override
  final String description =
      'Diagnose service connectivity, port conflicts, policy, and relay usage.';

  @override
  String get invocation => '${super.invocation} [network]';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.length > 1) usageException('Expected at most one [network].');
    final report = await diagnoseConnectivity(
      _ctx.buildEnvironment(this),
      networkQuery: rest.firstOrNull,
      probeNat: argResults!.flag('probe-nat'),
    );
    if (_ctx.isJson(this)) {
      _ctx.writeJson(report.toJson());
    } else if (!_ctx.isQuiet(this)) {
      _ctx.out.writeln(
        formatKeyValues([
          ('Scope', report.scope),
          ('Healthy', report.healthy),
          ('Service', report.serviceReachable ? 'reachable' : 'unavailable'),
          ('Service version', report.serviceVersion),
          ('Port conflicts', report.portConflicts.length),
          ('Policy violations', report.policyViolations.length),
          ('Failed instances', report.failedInstances.length),
          (
            'Relay peers',
            '${report.relayPeers}/${report.totalRemotePeers} '
                '(${(report.relayRatio * 100).toStringAsFixed(1)}%)',
          ),
          if (report.natType != null)
            (
              'NAT probe',
              '${report.natType} (${report.natPublicAddress ?? 'unknown'})',
            ),
        ]),
      );
      if (report.findings.isNotEmpty) {
        _ctx.out.writeln('');
        _ctx.out.writeln('Findings:');
        for (final finding in report.findings) {
          _ctx.out.writeln('  - $finding');
        }
      }
    } else if (!report.serviceReachable && report.serviceError != null) {
      _ctx.err.writeln(report.serviceError);
    }
    return report.serviceReachable
        ? CliExitCode.ok
        : CliExitCode.serviceUnavailable;
  }
}
