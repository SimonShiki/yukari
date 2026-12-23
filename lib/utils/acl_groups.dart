import 'package:yukari_core/models/acl.dart';
import 'package:yukari_core/utils/line_formats.dart';

/// Deduplicated, trimmed, non-empty group names declared in [acl].
List<String> declaredAclGroupsOf(AclConfig? acl) {
  final declares = acl?.group?.declares;
  if (declares == null || declares.isEmpty) return const [];
  final seen = <String>{};
  final result = <String>[];
  for (final item in declares) {
    final name = item.groupName.trim();
    if (name.isNotEmpty && seen.add(name)) result.add(name);
  }
  return List.unmodifiable(result);
}

/// Summary counts for displaying an [AclConfig] in [AdvancedAccessSection].
({int chains, int rules, int groups})? aclSummaryOf(AclConfig? acl) {
  if (acl == null) return null;
  var rules = 0;
  for (final chain in acl.chains) {
    rules += chain.rules.length;
  }
  final groupNames = <String>{};
  if (acl.group case final group?) {
    for (final declare in group.declares) {
      final name = declare.groupName.trim();
      if (name.isNotEmpty) groupNames.add(name);
    }
    for (final member in group.members) {
      final name = member.trim();
      if (name.isNotEmpty) groupNames.add(name);
    }
  }
  return (chains: acl.chains.length, rules: rules, groups: groupNames.length);
}

/// Splits multiline text into deduplicated trimmed non-empty tokens.
List<String> parseAclTokens(String text) {
  final seen = <String>{};
  return [
    for (final item in splitLines(text))
      if (item.isNotEmpty && seen.add(item)) item,
  ];
}

/// Splits port entries separated by commas, whitespace, or newlines.
List<String> parsePortTokens(String text) {
  final seen = <String>{};
  final result = <String>[];
  for (final raw in text.split(RegExp(r'[\s,]+'))) {
    final token = raw.trim();
    if (token.isNotEmpty && seen.add(token)) result.add(token);
  }
  return result;
}
