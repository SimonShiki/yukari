import 'package:args/command_runner.dart';

import '../errors.dart';
import '../use_cases/network_use_case.dart';
import 'context.dart';
import 'table.dart';

final class NetworkListCommand extends Command<int> {
  NetworkListCommand(this._ctx);
  final CliContext _ctx;

  @override
  final String name = 'list';

  @override
  final String description = 'List saved networks and their status.';

  @override
  Future<int> run() async {
    if (argResults!.rest.isNotEmpty) {
      usageException('Unexpected arguments: ${argResults!.rest.join(' ')}');
    }
    final items = await listNetworks(_ctx.buildEnvironment(this));
    if (_ctx.isJson(this)) {
      _ctx.writeJson({
        'networks': [for (final item in items) item.toJson()],
      });
    } else if (!_ctx.isQuiet(this)) {
      if (items.isEmpty) {
        _ctx.out.writeln('No saved networks.');
      } else {
        _ctx.out.writeln(
          formatTable(
            const ['ID', 'NAME', 'STATUS', 'MEMBERS', 'AUTOSTART', 'SECRET'],
            [
              for (final n in items)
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
    }
    return CliExitCode.ok;
  }
}

final class NetworkInspectCommand extends Command<int> {
  NetworkInspectCommand(this._ctx);
  final CliContext _ctx;

  @override
  final String name = 'inspect';

  @override
  final String description = 'Show redacted details for a network.';

  @override
  String get invocation => '${super.invocation} <network>';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.length != 1) usageException('Expected exactly one <network>.');
    final view = await inspectNetwork(_ctx.buildEnvironment(this), rest.single);
    if (_ctx.isJson(this)) {
      _ctx.writeJson(view.toJson());
    } else if (!_ctx.isQuiet(this)) {
      _ctx.out.writeln(
        formatKeyValues([
          ('ID', view.id),
          ('Name', view.networkName),
          ('Status', view.status),
          ('Auto-start', view.autoStart),
          ('Has secret', view.hasSecret),
          ('Members', view.memberCount),
          ('Virtual IPv4', view.localVirtualIpv4),
          ('Virtual IPv6', view.localVirtualIpv6),
          ('NAT type', view.localNatType),
          if (view.version != null) ('Version', view.version),
          if (view.errorMessage != null) ('Error', view.errorMessage),
        ]),
      );
      if (view.peers.isNotEmpty) {
        _ctx.out.writeln('');
        _ctx.out.writeln(
          formatTable(
            const ['PEER_ID', 'HOSTNAME', 'TYPE', 'LATENCY_MS', 'IPV4'],
            [
              for (final p in view.peers)
                [
                  p.peerId,
                  p.hostname,
                  p.connectionType,
                  p.latencyMs?.toString() ?? '-',
                  p.virtualIpv4 ?? '-',
                ],
            ],
          ),
        );
      }
      if (view.events.isNotEmpty) {
        _ctx.out.writeln('');
        _ctx.out.writeln('Recent events:');
        for (final event in view.events) {
          _ctx.out.writeln('  $event');
        }
      }
    }
    return CliExitCode.ok;
  }
}

final class NetworkPeersCommand extends Command<int> {
  NetworkPeersCommand(this._ctx);
  final CliContext _ctx;

  @override
  final String name = 'peers';

  @override
  final String description = 'List remote peers for a network.';

  @override
  String get invocation => '${super.invocation} <network>';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.length != 1) usageException('Expected exactly one <network>.');
    final result = await listPeers(_ctx.buildEnvironment(this), rest.single);
    if (_ctx.isJson(this)) {
      _ctx.writeJson({
        'id': result.id,
        'networkName': result.networkName,
        'status': result.status,
        'peers': [for (final p in result.peers) p.toJson()],
      });
    } else if (!_ctx.isQuiet(this)) {
      if (result.peers.isEmpty) {
        _ctx.out.writeln('No remote peers (${result.status}).');
      } else {
        _ctx.out.writeln(
          formatTable(
            const [
              'PEER_ID',
              'HOSTNAME',
              'TYPE',
              'LATENCY_MS',
              'PROTOCOLS',
              'NAT',
              'IPV4',
              'RX',
              'TX',
              'FEC',
            ],
            [
              for (final p in result.peers)
                [
                  p.peerId,
                  p.hostname,
                  p.connectionType,
                  p.latencyMs?.toString() ?? '-',
                  p.protocols.join(','),
                  p.natType,
                  p.virtualIpv4 ?? '-',
                  '${p.rxBytes}',
                  '${p.txBytes}',
                  '${p.fecActive}',
                ],
            ],
          ),
        );
      }
    }
    return CliExitCode.ok;
  }
}
