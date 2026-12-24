import 'package:args/command_runner.dart' show UsageException;
import 'package:json_rpc_2/json_rpc_2.dart' show RpcException;
import 'package:yukari_core/backend/service_backend.dart';
import 'package:yukari_core/storage/network_store.dart';
import 'package:yukari_core/views/network_resolver.dart';

import 'use_cases/network_validation_helper.dart';

/// Standard exit codes for the `yukari-cli` command.
abstract final class CliExitCode {
  static const int ok = 0;
  static const int runtimeError = 1;
  static const int serviceUnavailable = 2;
  static const int validationError = 3;
  static const int usageError = 64;
}

/// Thrown when a network violates `privilegedSetting()` security policy.
final class PolicyViolationException implements Exception {
  const PolicyViolationException({
    required this.networkId,
    required this.networkName,
    required this.reason,
  });

  final String networkId;
  final String networkName;
  final String reason;

  @override
  String toString() =>
      'Network "$networkName" ($networkId) violates security policy: $reason';
}

/// Thrown for invalid CLI/MCP input arguments or missing config files.
final class ConfigInputException implements Exception {
  const ConfigInputException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Thrown when a write operation fails config validation, conflicts, or policy.
final class ConfigValidationFailureException implements Exception {
  const ConfigValidationFailureException(this.result);

  final ConfigValidationResult result;

  @override
  String toString() => result.issues.isEmpty
      ? 'Configuration validation failed.'
      : result.issues
            .map((i) => '[${i.category}] ${i.field}: ${i.message}')
            .join('; ');
}

/// Returns an error message stripped of any [FormatException.source] text,
/// preventing secret leakage when parsing configs fails.
String safeErrorMessage(Object error) => switch (error) {
  FormatException e =>
    e.offset == null ? e.message : '${e.message} (at offset ${e.offset})',
  _ => error.toString(),
};

/// Maps [error] to a structured, secret-free JSON error payload.
Map<String, Object?> errorPayload(Object error) => switch (error) {
  UsageException e => {
    'ok': false,
    'code': 'usage_error',
    'message': e.message,
    'usage': e.usage,
  },
  ServiceUnavailableException e => {
    'ok': false,
    'code': 'service_unavailable',
    'message': e.toString(),
  },
  NetworkResolutionException e => {
    'ok': false,
    'code': e.kind == NetworkResolutionErrorKind.ambiguous
        ? 'ambiguous_network'
        : 'network_not_found',
    'message': e.message,
    if (e.candidateIds.isNotEmpty) 'candidateIds': e.candidateIds,
  },
  NetworkConflictException e => {
    'ok': false,
    'code': 'conflict',
    'networkId': e.networkId,
    'expectedUpdatedAt': e.expectedUpdatedAt.toUtc().toIso8601String(),
    'actualUpdatedAt': e.actualUpdatedAt.toUtc().toIso8601String(),
    'message': e.message,
  },
  PolicyViolationException e => {
    'ok': false,
    'code': 'policy_violation',
    'networkId': e.networkId,
    'networkName': e.networkName,
    'reason': e.reason,
    'message': e.toString(),
  },
  ConfigValidationFailureException e => {
    'ok': false,
    'code': 'validation_failed',
    'message': e.toString(),
    ...e.result.toJson(),
  },
  ConfigInputException e => {
    'ok': false,
    'code': 'invalid_input',
    'message': e.message,
  },
  RpcException e => {
    'ok': false,
    'code': 'rpc_error',
    'rpcCode': e.code,
    'message': e.message,
  },
  _ => {
    'ok': false,
    'code': 'internal_error',
    'message': safeErrorMessage(error),
  },
};
