import 'dart:io';

import 'package:yukari_core/diagnostics/network_validator.dart';
import 'package:yukari_core/models/network.dart';
import 'package:yukari_core/utils/easytier_config_serializer.dart';
import 'package:yukari_core/views/network_resolver.dart';
import 'package:yukari_core/views/redacted_network.dart';

import '../environment.dart';
import '../errors.dart';
import 'network_validation_helper.dart';

/// Validates raw TOML or JSON config [content] (read-only).
Future<ConfigValidationResult> validateConfigContent(
  YukariEnvironment env, {
  required String format,
  required String content,
  String? targetNetwork,
}) async {
  final normalizedFormat = format.trim().toLowerCase();
  if (normalizedFormat != 'toml' && normalizedFormat != 'json') {
    throw ConfigInputException(
      'Unsupported format "$format"; expected "toml" or "json".',
    );
  }

  final Network network;
  try {
    network = parseConfigInput(
      format: normalizedFormat,
      content: content,
      allowRedactedJson: true,
    );
  } catch (error) {
    return ConfigValidationResult(
      valid: false,
      policyAllowed: true,
      issues: [
        ValidationIssue(
          category: 'syntax',
          field: normalizedFormat,
          message:
              'Failed to parse $normalizedFormat: ${safeErrorMessage(error)}',
        ),
      ],
      conflicts: const [],
    );
  }

  final existing = await env.store().load();
  String? excludeId;
  if (targetNetwork != null && targetNetwork.trim().isNotEmpty) {
    excludeId = resolveNetwork(existing, targetNetwork.trim()).id;
  }

  return validateNetworkModel(
    network,
    networkId: excludeId,
    otherNetworks: existing,
  );
}

/// Validates a saved network resolved by [query].
Future<ConfigValidationResult> validateSavedNetwork(
  YukariEnvironment env,
  String query,
) async {
  final existing = await env.store().load();
  final resolved = resolveNetwork(existing, query);
  return validateNetworkModel(
    resolved.network,
    networkId: resolved.id,
    otherNetworks: existing,
  );
}

/// Validates either a file at [target] or a saved network matching [target].
Future<ConfigValidationResult> validateCliTarget(
  YukariEnvironment env,
  String target, {
  String? format,
  String? targetNetwork,
}) async {
  final file = File(target);
  if (await file.exists()) {
    final content = await file.readAsString();
    final inferred =
        format ?? (target.toLowerCase().endsWith('.json') ? 'json' : 'toml');
    return validateConfigContent(
      env,
      format: inferred,
      content: content,
      targetNetwork: targetNetwork,
    );
  }

  final looksLikeFile =
      target.contains(Platform.pathSeparator) ||
      (Platform.isWindows && target.contains('/')) ||
      target.toLowerCase().endsWith('.toml') ||
      target.toLowerCase().endsWith('.json');

  try {
    return await validateSavedNetwork(env, target);
  } on NetworkResolutionException {
    if (looksLikeFile) {
      throw ConfigInputException('Config file not found: $target');
    }
    rethrow;
  }
}

/// Exports [query] in `toml` or `json` format, redacting secrets by default.
Future<Object> exportConfig(
  YukariEnvironment env,
  String query, {
  String format = 'toml',
  bool includeSecrets = false,
}) async {
  final normalizedFormat = format.trim().toLowerCase();
  if (normalizedFormat != 'toml' && normalizedFormat != 'json') {
    throw ConfigInputException(
      'Unsupported format "$format"; expected "toml" or "json".',
    );
  }
  final networks = await env.store().load();
  final resolved = resolveNetwork(networks, query);
  if (normalizedFormat == 'toml') {
    return resolved.network.toEasyTierToml(includeSecrets: includeSecrets);
  }
  return includeSecrets
      ? resolved.network.toJson()
      : redactNetworkJson(resolved.network);
}
