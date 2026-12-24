import 'package:flutter/foundation.dart' show listEquals;
import 'package:yukari_core/models/acl.dart';
import 'package:yukari_core/models/acl_stats.dart';

import '../l10n/l10n.dart';
import 'byte_units.dart';

/// Primitive hit counter record for a single matched ACL rule.
typedef AclRuleHitCount = ({int packetCount, int byteCount});

/// 1-to-1 assignment of runtime [AclRuleStat] entries to configured chains
/// plus any leftover unmatched runtime rules.
final class AclStatsMatch {
  const AclStatsMatch({required this.byChain, required this.unmatched});

  final List<List<AclRuleStat?>> byChain;
  final List<AclRuleStat> unmatched;

  AclRuleStat? statAt(int chainIndex, int ruleIndex) {
    if (chainIndex < 0 || chainIndex >= byChain.length) return null;
    final chainStats = byChain[chainIndex];
    if (ruleIndex < 0 || ruleIndex >= chainStats.length) return null;
    return chainStats[ruleIndex];
  }
}

/// Formats packet and byte counters for display on ACL rules and connection rows.
String formatAclHitCount(int packets, int bytes, AppLocalizations l10n) =>
    l10n.aclStatsRuleHits(packets, formatBytes(bytes));

/// Computes for each rule in [chains] how many earlier rules across all chains
/// have identical normalized matching fields.
List<List<int>> ruleOccurrencesByChain(List<AclChain> chains) {
  final prior = <AclRule>[];
  final result = <List<int>>[];
  for (final chain in chains) {
    final chainOccurrences = <int>[];
    for (final rule in chain.rules) {
      var count = 0;
      for (final seen in prior) {
        if (_rulesEqualNormalized(seen, rule)) count++;
      }
      chainOccurrences.add(count);
      prior.add(rule);
    }
    result.add(chainOccurrences);
  }
  return result;
}

/// Matches configured [chains] against runtime [stats] 1-to-1 without letting
/// identical rules steal the same hit counter entry.
AclStatsMatch matchAclRuleStats(
  List<AclChain> chains,
  List<AclRuleStat> stats,
) {
  final byChain = [
    for (final chain in chains)
      List<AclRuleStat?>.filled(chain.rules.length, null),
  ];
  if (stats.isEmpty) {
    return AclStatsMatch(byChain: byChain, unmatched: const []);
  }
  final consumed = <int>{};

  // Pass 1: exact normalized match.
  for (var c = 0; c < chains.length; c++) {
    final rules = chains[c].rules;
    for (var r = 0; r < rules.length; r++) {
      for (var i = 0; i < stats.length; i++) {
        if (consumed.contains(i)) continue;
        if (_rulesEqualNormalized(rules[r], stats[i].rule)) {
          byChain[c][r] = stats[i];
          consumed.add(i);
          break;
        }
      }
    }
  }

  // Pass 2: name + priority + action match.
  for (var c = 0; c < chains.length; c++) {
    final rules = chains[c].rules;
    for (var r = 0; r < rules.length; r++) {
      if (byChain[c][r] != null) continue;
      final rule = rules[r];
      final name = rule.name.trim();
      if (name.isEmpty) continue;
      for (var i = 0; i < stats.length; i++) {
        if (consumed.contains(i)) continue;
        final candidate = stats[i].rule;
        if (candidate.name.trim() == name &&
            candidate.priority == rule.priority &&
            candidate.action == rule.action) {
          byChain[c][r] = stats[i];
          consumed.add(i);
          break;
        }
      }
    }
  }

  // Pass 3: unique remaining name match.
  final remainingRuleNames = <String, int>{};
  for (var c = 0; c < chains.length; c++) {
    final rules = chains[c].rules;
    for (var r = 0; r < rules.length; r++) {
      if (byChain[c][r] != null) continue;
      final name = rules[r].name.trim();
      if (name.isNotEmpty) {
        remainingRuleNames[name] = (remainingRuleNames[name] ?? 0) + 1;
      }
    }
  }
  final remainingStatIndex = <String, int?>{};
  for (var i = 0; i < stats.length; i++) {
    if (consumed.contains(i)) continue;
    final name = stats[i].rule.name.trim();
    if (name.isEmpty) continue;
    if (!remainingStatIndex.containsKey(name)) {
      remainingStatIndex[name] = i;
    } else {
      remainingStatIndex[name] = null;
    }
  }
  for (var c = 0; c < chains.length; c++) {
    final rules = chains[c].rules;
    for (var r = 0; r < rules.length; r++) {
      if (byChain[c][r] != null) continue;
      final name = rules[r].name.trim();
      if (name.isEmpty || remainingRuleNames[name] != 1) continue;
      final index = remainingStatIndex[name];
      if (index != null && consumed.add(index)) {
        byChain[c][r] = stats[index];
      }
    }
  }

  final unmatched = consumed.length == stats.length
      ? const <AclRuleStat>[]
      : [
          for (var i = 0; i < stats.length; i++)
            if (!consumed.contains(i)) stats[i],
        ];
  return AclStatsMatch(byChain: byChain, unmatched: unmatched);
}

/// Matches a configured [AclRule] against runtime [stats] returned by
/// `GetAclStats`, selecting the [occurrence]-th duplicate when identical rules
/// exist.
AclRuleStat? matchRuleStat(
  AclRule rule,
  List<AclRuleStat> stats, {
  int occurrence = 0,
}) {
  if (stats.isEmpty || occurrence < 0) return null;
  var exactSeen = 0;
  for (var i = 0; i < stats.length; i++) {
    if (!_rulesEqualNormalized(rule, stats[i].rule)) continue;
    if (exactSeen == occurrence) return stats[i];
    exactSeen++;
  }
  if (exactSeen > 0) return null;
  final name = rule.name.trim();
  if (name.isEmpty) return null;
  var fallbackSeen = 0;
  for (var i = 0; i < stats.length; i++) {
    final candidate = stats[i].rule;
    if (candidate.name.trim() == name &&
        candidate.priority == rule.priority &&
        candidate.action == rule.action) {
      if (fallbackSeen == occurrence) return stats[i];
      fallbackSeen++;
    }
  }
  if (fallbackSeen > 0 || occurrence != 0) return null;
  int? singleNameMatch;
  for (var i = 0; i < stats.length; i++) {
    if (stats[i].rule.name.trim() != name) continue;
    if (singleNameMatch != null) return null;
    singleNameMatch = i;
  }
  return singleNameMatch == null ? null : stats[singleNameMatch];
}

/// Returns runtime [stats] entries not matched to any rule inside [acl].
List<AclRuleStat> unmatchedRuleStats(AclConfig? acl, List<AclRuleStat> stats) =>
    matchAclRuleStats(acl?.chains ?? const <AclChain>[], stats).unmatched;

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
    listEquals(
      _normalizeList(a.sourceGroups),
      _normalizeList(b.sourceGroups),
    ) &&
    listEquals(
      _normalizeList(a.destinationGroups),
      _normalizeList(b.destinationGroups),
    );

List<String> _normalizeList(List<String> values) =>
    [for (final value in values) value.trim()]..sort();
