import 'dart:convert';

import 'package:yukari_core/daemon/network_policy.dart';
import 'package:yukari_core/diagnostics/network_conflicts.dart';
import 'package:yukari_core/diagnostics/network_validator.dart';
import 'package:yukari_core/models/network.dart';
import 'package:yukari_core/utils/easytier_config_parser.dart';

import '../errors.dart';

/// Result of validating a network configuration (syntax, fields, conflicts,
/// and security policy).
final class ConfigValidationResult {
  const ConfigValidationResult({
    required this.valid,
    required this.policyAllowed,
    required this.issues,
    required this.conflicts,
    this.targetNetworkId,
  });

  final bool valid;
  final bool policyAllowed;
  final List<ValidationIssue> issues;
  final List<NetworkPortConflict> conflicts;
  final String? targetNetworkId;

  Map<String, Object?> toJson() => {
    'valid': valid,
    'policyAllowed': policyAllowed,
    if (targetNetworkId != null) 'targetNetworkId': targetNetworkId,
    'issues': [for (final i in issues) i.toJson()],
    'conflicts': [for (final c in conflicts) c.toJson()],
  };
}

/// Parses TOML or JSON config [content] into a [Network].
///
/// When [allowRedactedJson] is false (for write operations), rejects redacted
/// JSON payloads that would silently strip existing secrets.
Network parseConfigInput({
  required String format,
  required String content,
  required bool allowRedactedJson,
}) {
  final normalized = format.trim().toLowerCase();
  if (normalized != 'toml' && normalized != 'json') {
    throw ConfigInputException(
      'Unsupported format "$format"; expected "toml" or "json".',
    );
  }
  if (normalized == 'toml') {
    return parseEasyTierConfig(content);
  }

  final decoded = jsonDecode(content);
  if (decoded is! Map<String, Object?>) {
    throw const FormatException('Root JSON value must be an object');
  }
  if (!allowRedactedJson) {
    _rejectRedactedJsonSecrets(decoded);
  }
  final normalizedMap = Map<String, dynamic>.from(decoded);
  if (allowRedactedJson &&
      normalizedMap['managedCredentials'] is List<Object?>) {
    final creds = normalizedMap['managedCredentials'] as List<Object?>;
    normalizedMap['managedCredentials'] = [
      for (final item in creds)
        if (item is Map)
          <String, dynamic>{
            ...Map<String, dynamic>.from(item),
            if (!item.containsKey('secret')) 'secret': 'redacted',
          }
        else
          item,
    ];
  }
  final network = Network.fromJson(normalizedMap);
  if (!allowRedactedJson) {
    _rejectRedactedUriCredentials(network);
  }
  return network;
}

void _rejectRedactedJsonSecrets(Map<String, Object?> json) {
  if (json['hasSecret'] == true && json['networkSecret'] == null) {
    throw const ConfigInputException(
      'Refusing to apply redacted JSON: "hasSecret" is true but '
      '"networkSecret" is missing. Export with --include-secrets or use '
      '"network update" to patch fields without wiping secrets.',
    );
  }
  if (json['vpnPortal'] case final Map<String, Object?> portal) {
    if (portal['hasPrivateKey'] == true &&
        portal['wireguardPrivateKey'] == null) {
      throw const ConfigInputException(
        'Refusing to apply redacted JSON: vpnPortal.hasPrivateKey is true but '
        '"wireguardPrivateKey" is missing.',
      );
    }
  }
  if (json['secureMode'] case final Map<String, Object?> secureMode) {
    if (secureMode['hasPrivateKey'] == true &&
        secureMode['localPrivateKey'] == null) {
      throw const ConfigInputException(
        'Refusing to apply redacted JSON: secureMode.hasPrivateKey is true '
        'but "localPrivateKey" is missing.',
      );
    }
  }
  if (json['managedCredentials'] case final List<Object?> creds) {
    for (final item in creds) {
      if (item is Map && !item.containsKey('secret')) {
        throw const ConfigInputException(
          'Refusing to apply redacted JSON: managedCredentials entry is '
          'missing "secret".',
        );
      }
    }
  }
}

void _rejectRedactedUriCredentials(Network network) {
  bool isRedacted(Uri? uri) => uri != null && uri.userInfo == '***';
  if (isRedacted(network.socks5Proxy) ||
      network.nodes.any((n) => isRedacted(n.url)) ||
      network.mappedListeners.any(isRedacted) ||
      network.listeners.any((l) => isRedacted(Uri.tryParse(l)))) {
    throw const ConfigInputException(
      'Refusing to apply redacted URI credentials ("***@"). Export with '
      '--include-secrets or replace with real credentials.',
    );
  }
}

/// Rejects redacted TOML input: checks placeholder URI credentials (`***@`),
/// and for existing targets refuses to silently strip secrets stored on
/// [existing] unless re-supplied (pass `--include-secrets` on export).
void assertTomlDoesNotStripSecrets(Network parsed, Network? existing) {
  _rejectRedactedUriCredentials(parsed);
  if (existing == null) return;
  if ((existing.networkSecret?.isNotEmpty ?? false) &&
      (parsed.networkSecret == null || parsed.networkSecret!.isEmpty)) {
    throw const ConfigInputException(
      'Refusing to apply TOML without "network_identity.network_secret" to '
      'a network that has a secret. Export with --include-secrets or use '
      '"network update" to patch fields without wiping secrets.',
    );
  }
  if ((existing.vpnPortal?.wireguardPrivateKey?.isNotEmpty ?? false) &&
      parsed.vpnPortal != null &&
      (parsed.vpnPortal!.wireguardPrivateKey == null ||
          parsed.vpnPortal!.wireguardPrivateKey!.isEmpty)) {
    throw const ConfigInputException(
      'Refusing to apply TOML without '
      '"vpn_portal_config.wireguard_private_key" to a network that has a '
      'VPN portal private key.',
    );
  }
  if ((existing.secureMode?.localPrivateKey?.isNotEmpty ?? false) &&
      parsed.secureMode != null &&
      (parsed.secureMode!.localPrivateKey == null ||
          parsed.secureMode!.localPrivateKey!.isEmpty)) {
    throw const ConfigInputException(
      'Refusing to apply TOML without "secure_mode.local_private_key" to a '
      'network that has a secure mode private key.',
    );
  }
}

/// Validates [network] fields, optional uniqueness of `networkName`, port
/// conflicts against [otherNetworks], and `privilegedSetting()` policy.
ConfigValidationResult validateNetworkModel(
  Network network, {
  String? networkId,
  required Map<String, Network> otherNetworks,
  bool checkUniqueName = false,
}) {
  final issues = <ValidationIssue>[...validateNetworkFields(network)];

  if (checkUniqueName) {
    final trimmedName = network.networkName.trim();
    for (final entry in otherNetworks.entries) {
      if (networkId != null && entry.key == networkId) continue;
      if (entry.value.networkName.trim() == trimmedName) {
        issues.add(
          ValidationIssue(
            category: 'field',
            field: 'networkName',
            message: 'A network named "$trimmedName" already exists.',
          ),
        );
        break;
      }
    }
  }

  final conflicts = auditNetworkPortConflicts(
    network,
    networkId: networkId,
    otherNetworks: otherNetworks,
  );
  for (final conflict in conflicts) {
    final target = conflict.isSelfConflict
        ? conflict.conflictWithSource
        : '${conflict.conflictWithNetworkName ?? conflict.conflictWithNetworkId} '
              '(${conflict.conflictWithSource})';
    issues.add(
      ValidationIssue(
        category: 'conflict',
        field: conflict.source,
        message: 'Port conflict on ${conflict.binding} with $target',
      ),
    );
  }

  final policyReason = privilegedSetting(network);
  if (policyReason != null) {
    issues.add(
      ValidationIssue(
        category: 'policy',
        field: 'privilegedSetting',
        message: 'Disallowed privileged setting: $policyReason',
      ),
    );
  }

  return ConfigValidationResult(
    valid: issues.isEmpty,
    policyAllowed: policyReason == null,
    issues: issues,
    conflicts: conflicts,
    targetNetworkId: networkId,
  );
}

/// Parses an optional ISO-8601 `expectedUpdatedAt` timestamp string.
DateTime? parseExpectedUpdatedAt(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final parsed = DateTime.tryParse(raw.trim());
  if (parsed == null) {
    throw ConfigInputException(
      'Invalid expectedUpdatedAt timestamp "$raw"; expected ISO-8601.',
    );
  }
  return parsed.toUtc();
}
