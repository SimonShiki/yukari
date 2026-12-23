import 'dart:convert';

import 'package:toml/toml.dart';
import 'package:yukari_core/diagnostics/acl_validator.dart';
import 'package:yukari_core/models/acl.dart';
import 'package:yukari_core/utils/easytier_acl_parser.dart';

/// Encodes [acl] as an EasyTier TOML `[acl]` document.
String exportAclToml(AclConfig acl) =>
    TomlDocument.fromMap({'acl': acl.toJson()}).toString();

/// Encodes [acl] as formatted JSON.
String exportAclJson(AclConfig acl) =>
    const JsonEncoder.withIndent('  ').convert(acl.toJson());

/// Parses and validates an ACL configuration from either TOML or JSON text.
AclConfig parseAclText(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    throw const FormatException('ACL configuration cannot be empty');
  }

  final AclConfig parsed;
  if (trimmed.startsWith('{')) {
    final decoded = jsonDecode(trimmed);
    if (decoded is! Map) {
      throw const FormatException('Expected a JSON object');
    }
    parsed = AclConfig.fromJson(Map<String, Object?>.from(decoded));
  } else {
    final map = TomlDocument.parse(trimmed).toMap();
    final inner = map['acl'];
    if (inner is Map) {
      parsed = parseEasyTierAcl(inner);
    } else {
      parsed = parseEasyTierAcl(map);
    }
  }

  final issues = validateAclConfig(parsed);
  if (issues.isNotEmpty) {
    throw FormatException(issues.first.message);
  }
  return parsed;
}
