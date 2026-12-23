import 'package:flutter/foundation.dart' show listEquals;
import 'package:yukari_core/models/acl.dart';
import 'package:yukari_core/models/acl_stats.dart';

import '../l10n/l10n.dart';
import 'byte_units.dart';

/// Formats packet and byte counters for display on ACL rules and connection rows.
String formatAclHitCount(int packets, int bytes, AppLocalizations l10n) =>
    l10n.aclStatsRuleHits(packets, formatBytes(bytes));

/// Matches a configured [AclRule] against runtime [stats] returned by `GetAclStats`.
AclRuleStat? matchRuleStat(AclRule rule, List<AclRuleStat> stats) {
  final index = _matchRuleStatIndex(rule, stats);
  return index == null ? null : stats[index];
}

/// Returns runtime [stats] entries not matched to any rule inside [acl].
List<AclRuleStat> unmatchedRuleStats(AclConfig? acl, List<AclRuleStat> stats) {
  if (stats.isEmpty) return const [];
  final matched = <int>{};
  for (final chain in acl?.chains ?? const <AclChain>[]) {
    for (final rule in chain.rules) {
      if (_matchRuleStatIndex(rule, stats) case final int index) {
        matched.add(index);
      }
    }
  }
  return [
    for (var i = 0; i < stats.length; i++)
      if (!matched.contains(i)) stats[i],
  ];
}

int? _matchRuleStatIndex(AclRule rule, List<AclRuleStat> stats) {
  if (stats.isEmpty) return null;
  for (var i = 0; i < stats.length; i++) {
    if (_rulesEqualNormalized(rule, stats[i].rule)) return i;
  }
  final name = rule.name.trim();
  if (name.isEmpty) return null;
  for (var i = 0; i < stats.length; i++) {
    final candidate = stats[i].rule;
    if (candidate.name.trim() == name &&
        candidate.priority == rule.priority &&
        candidate.action == rule.action) {
      return i;
    }
  }
  int? singleNameMatch;
  for (var i = 0; i < stats.length; i++) {
    if (stats[i].rule.name.trim() != name) continue;
    if (singleNameMatch != null) return null;
    singleNameMatch = i;
  }
  return singleNameMatch;
}

bool _rulesEqualNormalized(AclRule a, AclRule b) =>
    a.name.trim() == b.name.trim() &&
    a.priority == b.priority &&
    a.action == b.action &&
    a.protocol == b.protocol &&
    a.stateful == b.stateful &&
    a.rateLimit == b.rateLimit &&
    a.burstLimit == b.burstLimit &&
    listEquals(_normalizeList(a.ports), _normalizeList(b.ports)) &&
    listEquals(_normalizeList(a.sourceIps), _normalizeList(b.sourceIps)) &&
    listEquals(
      _normalizeList(a.destinationIps),
      _normalizeList(b.destinationIps),
    ) &&
    listEquals(_normalizeList(a.sourcePorts), _normalizeList(b.sourcePorts)) &&
    listEquals(_normalizeList(a.sourceGroups), _normalizeList(b.sourceGroups)) &&
    listEquals(
      _normalizeList(a.destinationGroups),
      _normalizeList(b.destinationGroups),
    );

List<String> _normalizeList(List<String> values) =>
    [for (final value in values) value.trim()]..sort();
