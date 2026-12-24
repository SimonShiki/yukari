import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';

import '../errors.dart';
import '../use_cases/config_use_case.dart';
import '../use_cases/config_write_use_case.dart';
import '../use_cases/network_validation_helper.dart';
import 'context.dart';

final class ConfigCommand extends Command<int> {
  ConfigCommand(CliContext ctx) {
    addSubcommand(_ConfigValidateCommand(ctx));
    addSubcommand(_ConfigExportCommand(ctx));
    addSubcommand(_ConfigImportCommand(ctx));
    addSubcommand(_ConfigApplyCommand(ctx));
  }

  @override
  final String name = 'config';

  @override
  final String description =
      'Validate, export, import, and apply Yukari network configs.';
}

final class _ConfigValidateCommand extends Command<int> {
  _ConfigValidateCommand(this._ctx) {
    argParser
      ..addOption(
        'format',
        allowed: const ['toml', 'json'],
        help: 'Config format when validating a file or stdin.',
      )
      ..addOption(
        'target-network',
        help: 'Existing network ID or name to exclude from self-conflicts.',
      );
  }

  final CliContext _ctx;

  @override
  final String name = 'validate';

  @override
  final String description =
      'Validate config syntax, fields, port conflicts, and security policy.';

  @override
  String get invocation => '${super.invocation} [file | - | <network>]';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    final format = argResults!.option('format');
    final targetNetwork = argResults!.option('target-network');
    final env = _ctx.buildEnvironment(this);
    final ConfigValidationResult result;

    if (rest.isEmpty || (rest.length == 1 && rest.single == '-')) {
      if (rest.isEmpty && stdin.hasTerminal) {
        usageException('Expected a file path, "-", <network>, or piped stdin.');
      }
      final content = await stdin.transform(utf8.decoder).join();
      result = await validateConfigContent(
        env,
        format: format ?? 'toml',
        content: content,
        targetNetwork: targetNetwork,
      );
    } else if (rest.length == 1) {
      result = await validateCliTarget(
        env,
        rest.single,
        format: format,
        targetNetwork: targetNetwork,
      );
    } else {
      usageException('Expected at most one [file | - | <network>] argument.');
    }

    if (_ctx.isJson(this)) {
      _ctx.writeJson(result.toJson());
    } else if (!_ctx.isQuiet(this)) {
      if (result.valid) {
        _ctx.out.writeln('Configuration is valid.');
      } else {
        for (final issue in result.issues) {
          _ctx.out.writeln(
            '[${issue.category}] ${issue.field}: ${issue.message}',
          );
        }
      }
    }
    return result.valid ? CliExitCode.ok : CliExitCode.validationError;
  }
}

final class _ConfigExportCommand extends Command<int> {
  _ConfigExportCommand(this._ctx) {
    argParser
      ..addOption(
        'format',
        allowed: const ['toml', 'json'],
        defaultsTo: 'toml',
        help: 'Output format (toml or json).',
      )
      ..addFlag(
        'include-secrets',
        negatable: false,
        help: 'Include raw secrets in the exported configuration.',
      );
  }

  final CliContext _ctx;

  @override
  final String name = 'export';

  @override
  final String description =
      'Export a saved network configuration (redacted by default).';

  @override
  String get invocation => '${super.invocation} <network>';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.length != 1) usageException('Expected exactly one <network>.');
    final format = argResults!.option('format')!;
    final includeSecrets = argResults!.flag('include-secrets');
    final exported = await exportConfig(
      _ctx.buildEnvironment(this),
      rest.single,
      format: format,
      includeSecrets: includeSecrets,
    );
    if (format == 'json' || _ctx.isJson(this)) {
      _ctx.writeJson(
        exported is String ? {'format': format, 'content': exported} : exported,
      );
    } else {
      _ctx.out.write(exported);
      if (exported is String && !exported.endsWith('\n')) {
        _ctx.out.writeln('');
      }
    }
    return CliExitCode.ok;
  }
}

final class _ConfigImportCommand extends Command<int> {
  _ConfigImportCommand(this._ctx) {
    argParser
      ..addOption('name', help: 'Override networkName in the imported config.')
      ..addOption(
        'id',
        help: 'Optional explicit network ID (defaults to UUID).',
      )
      ..addOption(
        'format',
        allowed: const ['toml', 'json'],
        help: 'Config format (inferred from extension or toml for stdin).',
      )
      ..addFlag('auto-start', negatable: false, help: 'Start on service boot.');
  }

  final CliContext _ctx;

  @override
  final String name = 'import';

  @override
  final String description =
      'Import a TOML or full JSON config as a new network.';

  @override
  String get invocation => '${super.invocation} <file | ->';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.length != 1) usageException('Expected <file> or "-".');
    final source = await _readConfigSource(
      rest.single,
      formatOption: argResults!.option('format'),
    );
    final res = await importNetworkConfig(
      _ctx.buildEnvironment(this),
      format: source.format,
      content: source.content,
      id: argResults!.option('id'),
      nameOverride: argResults!.option('name'),
      autoStart: argResults!.wasParsed('auto-start')
          ? argResults!.flag('auto-start')
          : null,
    );
    if (_ctx.isJson(this)) {
      _ctx.writeJson(res.toJson());
    } else if (!_ctx.isQuiet(this)) {
      _ctx.out.writeln('Imported ${res.network.networkName} (${res.id}).');
    }
    return CliExitCode.ok;
  }
}

final class _ConfigApplyCommand extends Command<int> {
  _ConfigApplyCommand(this._ctx) {
    argParser
      ..addOption(
        'format',
        allowed: const ['toml', 'json'],
        help: 'Config format (inferred from extension or toml for stdin).',
      )
      ..addOption(
        'expected-updated-at',
        help: 'Optimistic lock timestamp (ISO-8601 UTC).',
      );
  }

  final CliContext _ctx;

  @override
  final String name = 'apply';

  @override
  final String description =
      'Replace an existing network configuration from a TOML or full JSON file.';

  @override
  String get invocation => '${super.invocation} <network> <file | ->';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.length != 2) {
      usageException('Expected <network> and <file | ->.');
    }
    final source = await _readConfigSource(
      rest[1],
      formatOption: argResults!.option('format'),
    );
    final res = await applyNetworkConfig(
      _ctx.buildEnvironment(this),
      rest[0],
      format: source.format,
      content: source.content,
      expectedUpdatedAt: parseExpectedUpdatedAt(
        argResults!.option('expected-updated-at'),
      ),
    );
    if (_ctx.isJson(this)) {
      _ctx.writeJson(res.toJson());
    } else if (!_ctx.isQuiet(this)) {
      final note = res.restartRequired
          ? ' (restart the running network to apply changes)'
          : '';
      _ctx.out.writeln(
        'Applied config to ${res.network.networkName} (${res.id}).$note',
      );
    }
    return CliExitCode.ok;
  }
}

Future<({String format, String content})> _readConfigSource(
  String pathOrDash, {
  String? formatOption,
}) async {
  if (pathOrDash == '-') {
    final content = await stdin.transform(utf8.decoder).join();
    return (format: formatOption ?? 'toml', content: content);
  }
  final file = File(pathOrDash);
  if (!await file.exists()) {
    throw ConfigInputException('Config file not found: $pathOrDash');
  }
  final inferred =
      formatOption ??
      (pathOrDash.toLowerCase().endsWith('.json') ? 'json' : 'toml');
  return (format: inferred, content: await file.readAsString());
}
