import 'package:flutter/foundation.dart' show listEquals, mapEquals;
import 'package:yukari_core/models/acl.dart';
import 'package:yukari_core/models/acl_stats.dart';

/// Structural equality check for runtime [AclStats], matching the explicit
/// `same*` convention used elsewhere instead of overloading `==`.
bool sameAclStats(AclStats? a, AclStats? b) =>
    identical(a, b) ||
    (a != null &&
        b != null &&
        mapEquals(a.global, b.global) &&
        sameAclRuleStats(a.rules, b.rules) &&
        sameAclConnTrackEntries(a.connTrack, b.connTrack));

/// Order-sensitive structural equality check for [AclRuleStat] lists.
bool sameAclRuleStats(List<AclRuleStat> a, List<AclRuleStat> b) =>
    identical(a, b) ||
    (a.length == b.length &&
        a.indexed.every((entry) => sameAclRuleStat(entry.$2, b[entry.$1])));

/// Structural equality check for a single [AclRuleStat].
bool sameAclRuleStat(AclRuleStat a, AclRuleStat b) =>
    identical(a, b) ||
    (a.packetCount == b.packetCount &&
        a.byteCount == b.byteCount &&
        _sameAclRule(a.rule, b.rule));

/// Order-sensitive structural equality check for [AclConnTrackEntry] lists.
bool sameAclConnTrackEntries(
  List<AclConnTrackEntry> a,
  List<AclConnTrackEntry> b,
) =>
    identical(a, b) ||
    (a.length == b.length &&
        a.indexed.every(
          (entry) => sameAclConnTrackEntry(entry.$2, b[entry.$1]),
        ));

/// Structural equality check for a single [AclConnTrackEntry].
bool sameAclConnTrackEntry(AclConnTrackEntry a, AclConnTrackEntry b) =>
    identical(a, b) ||
    (a.srcAddr == b.srcAddr &&
        a.dstAddr == b.dstAddr &&
        a.protocol == b.protocol &&
        a.state == b.state &&
        a.createdAt == b.createdAt &&
        a.lastSeen == b.lastSeen &&
        a.packetCount == b.packetCount &&
        a.byteCount == b.byteCount);

bool _sameAclRule(AclRule a, AclRule b) =>
    identical(a, b) ||
    (a.name == b.name &&
        a.description == b.description &&
        a.priority == b.priority &&
        a.enabled == b.enabled &&
        a.protocol == b.protocol &&
        a.action == b.action &&
        a.rateLimit == b.rateLimit &&
        a.burstLimit == b.burstLimit &&
        a.stateful == b.stateful &&
        listEquals(a.ports, b.ports) &&
        listEquals(a.sourceIps, b.sourceIps) &&
        listEquals(a.destinationIps, b.destinationIps) &&
        listEquals(a.sourcePorts, b.sourcePorts) &&
        listEquals(a.sourceGroups, b.sourceGroups) &&
        listEquals(a.destinationGroups, b.destinationGroups));
