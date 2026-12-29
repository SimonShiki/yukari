import 'dart:io';

import 'package:args/command_runner.dart';

import '../errors.dart';
import '../use_cases/config_write_use_case.dart';
import '../use_cases/network_validation_helper.dart';
import 'context.dart';

final class NetworkCreateCommand extends Command<int> {
  NetworkCreateCommand(this._ctx) {
    argParser
      ..addOption(
        'id',
        help: 'Optional explicit network ID (defaults to UUID).',
      )
      ..addOption('hostname', help: 'Local hostname in the virtual network.')
      ..addOption(
        'ipv4',
        help: 'Static virtual IPv4 CIDR (e.g. 10.144.0.1/24).',
      )
      ..addFlag('dhcp', defaultsTo: true, help: 'Enable virtual IPv4 DHCP.')
      ..addMultiOption('peer', help: 'Peer node URL (repeatable).')
      ..addMultiOption('listener', help: 'Local listener URI (repeatable).')
      ..addFlag('auto-start', negatable: false, help: 'Start on service boot.')
      ..addOption(
        'secret',
        help:
            'Deprecated: exposes the secret in process lists and shell '
            'history. Use --secret-env or --secret-stdin instead.',
      )
      ..addOption(
        'secret-env',
        help: 'Read network secret from the named environment variable.',
      )
      ..addFlag(
        'secret-stdin',
        negatable: false,
        help: 'Read network secret from standard input.',
      );
  }

  final CliContext _ctx;

  @override
  final String name = 'create';

  @override
  final String description = 'Create a new saved network.';

  @override
  String get invocation => '${super.invocation} <name>';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.length != 1) usageException('Expected exactly one <name>.');
    final rawSecret = argResults!.option('secret');
    final secretEnv = argResults!.option('secret-env');
    final secretStdin = argResults!.flag('secret-stdin');
    final secretSources = [
      rawSecret != null,
      secretEnv != null,
      secretStdin,
    ].where((set) => set).length;
    if (secretSources > 1) {
      usageException(
        'Pass at most one of --secret, --secret-env, or --secret-stdin.',
      );
    }
    String? secret = rawSecret;
    if (rawSecret != null) {
      _ctx.err.writeln(
        'Warning: --secret is deprecated and may expose secrets in process '
        'lists and shell history; use --secret-env or --secret-stdin instead.',
      );
    }
    if (secretEnv != null) {
      secret = Platform.environment[secretEnv];
      if (secret == null) {
        throw ConfigInputException(
          'Environment variable "$secretEnv" is not set.',
        );
      }
    } else if (secretStdin) {
      final rawInput = await _ctx.readSecretStdin();
      final stripped = rawInput.replaceFirst(RegExp(r'\r?\n$'), '');
      if (stripped.isEmpty) {
        throw const ConfigInputException('No secret was provided on stdin.');
      }
      secret = stripped;
    }

    final listeners = argResults!.wasParsed('listener')
        ? argResults!.multiOption('listener')
        : null;
    final res = await createNetwork(
      _ctx.buildEnvironment(this),
      networkName: rest.single,
      id: argResults!.option('id'),
      hostname: argResults!.option('hostname'),
      ipv4: argResults!.option('ipv4'),
      dhcp: argResults!.flag('dhcp'),
      peers: argResults!.multiOption('peer'),
      listeners: listeners,
      autoStart: argResults!.flag('auto-start'),
      secret: secret,
    );
    if (_ctx.isJson(this)) {
      _ctx.writeJson(res.toJson());
    } else if (!_ctx.isQuiet(this)) {
      _ctx.out.writeln('Created ${res.network.networkName} (${res.id}).');
    }
    return CliExitCode.ok;
  }
}

final class NetworkUpdateCommand extends Command<int> {
  NetworkUpdateCommand(this._ctx) {
    argParser
      ..addOption('name', help: 'Rename the network.')
      ..addOption('hostname', help: 'Set or clear (empty) the local hostname.')
      ..addOption('ipv4', help: 'Set or clear (empty) the static IPv4 CIDR.')
      ..addFlag('dhcp', defaultsTo: true, help: 'Enable or disable IPv4 DHCP.')
      ..addFlag('auto-start', help: 'Enable or disable auto-start on boot.')
      ..addMultiOption('add-peer', help: 'Add peer URL (repeatable).')
      ..addMultiOption(
        'remove-peer',
        help: 'Remove peer URL/name (repeatable).',
      )
      ..addMultiOption('add-listener', help: 'Add listener URI (repeatable).')
      ..addMultiOption(
        'remove-listener',
        help: 'Remove listener URI (repeatable).',
      )
      ..addOption('mtu', help: 'Set tunnel MTU (576..65535).')
      ..addOption(
        'expected-updated-at',
        help: 'Optimistic lock timestamp (ISO-8601 UTC).',
      );
  }

  final CliContext _ctx;

  @override
  final String name = 'update';

  @override
  final String description =
      'Patch fields of a saved network without touching stored secrets.';

  @override
  String get invocation => '${super.invocation} <network>';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.length != 1) usageException('Expected exactly one <network>.');
    final parsed = argResults!;
    int? mtu;
    if (parsed.option('mtu') case final rawMtu?) {
      mtu = int.tryParse(rawMtu);
      if (mtu == null) throw ConfigInputException('Invalid --mtu: "$rawMtu".');
    }
    final res = await updateNetwork(
      _ctx.buildEnvironment(this),
      rest.single,
      networkName: parsed.option('name'),
      hostname: parsed.option('hostname'),
      ipv4: parsed.option('ipv4'),
      dhcp: parsed.wasParsed('dhcp') ? parsed.flag('dhcp') : null,
      autoStart: parsed.wasParsed('auto-start')
          ? parsed.flag('auto-start')
          : null,
      addPeers: parsed.multiOption('add-peer'),
      removePeers: parsed.multiOption('remove-peer'),
      addListeners: parsed.multiOption('add-listener'),
      removeListeners: parsed.multiOption('remove-listener'),
      mtu: mtu,
      expectedUpdatedAt: parseExpectedUpdatedAt(
        parsed.option('expected-updated-at'),
      ),
    );
    if (_ctx.isJson(this)) {
      _ctx.writeJson(res.toJson());
    } else if (!_ctx.isQuiet(this)) {
      final note = res.restartRequired
          ? ' (restart the running network to apply changes)'
          : '';
      _ctx.out.writeln('Updated ${res.network.networkName} (${res.id}).$note');
    }
    return CliExitCode.ok;
  }
}

final class NetworkDeleteCommand extends Command<int> {
  NetworkDeleteCommand(this._ctx) {
    argParser
      ..addFlag(
        'stop',
        negatable: false,
        help: 'Stop the network if it is currently running before deleting.',
      )
      ..addOption(
        'expected-updated-at',
        help: 'Optimistic lock timestamp (ISO-8601 UTC).',
      );
  }

  final CliContext _ctx;

  @override
  final String name = 'delete';

  @override
  final String description = 'Delete a saved network from networks.json.';

  @override
  String get invocation => '${super.invocation} <network>';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.length != 1) usageException('Expected exactly one <network>.');
    final res = await deleteNetwork(
      _ctx.buildEnvironment(this),
      rest.single,
      stopIfRunning: argResults!.flag('stop'),
      expectedUpdatedAt: parseExpectedUpdatedAt(
        argResults!.option('expected-updated-at'),
      ),
    );
    if (_ctx.isJson(this)) {
      _ctx.writeJson({
        'ok': true,
        'action': 'delete',
        'id': res.id,
        'networkName': res.networkName,
        'stoppedBeforeDelete': res.stoppedBeforeDelete,
      });
    } else if (!_ctx.isQuiet(this)) {
      _ctx.out.writeln('Deleted ${res.networkName} (${res.id}).');
    }
    return CliExitCode.ok;
  }
}
