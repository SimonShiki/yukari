import 'acl.dart';
import 'peer.dart';

/// Runtime hit counters for a single ACL rule.
final class AclRuleStat {
  const AclRuleStat({
    required this.rule,
    this.packetCount = 0,
    this.byteCount = 0,
  });

  final AclRule rule;
  final int packetCount;
  final int byteCount;

  factory AclRuleStat.fromJson(Map<String, Object?> json) {
    final rawRule = json['rule'];
    final rule = rawRule is Map
        ? AclRule.fromJson(Map<String, Object?>.from(rawRule))
        : AclRule(enabled: false);
    final rawStat = json['stat'];
    final stat = rawStat is Map
        ? Map<String, Object?>.from(rawStat)
        : const <String, Object?>{};
    return AclRuleStat(
      rule: rule,
      packetCount: _parseInt(stat['packet_count'] ?? json['packet_count']),
      byteCount: _parseInt(stat['byte_count'] ?? json['byte_count']),
    );
  }

  Map<String, Object?> toJson() => {
    'rule': rule.toJson(),
    'stat': {'packet_count': packetCount, 'byte_count': byteCount},
  };
}

/// Active stateful connection tracking entry reported by `GetAclStats`.
final class AclConnTrackEntry {
  const AclConnTrackEntry({
    required this.srcAddr,
    required this.dstAddr,
    this.protocol = AclProtocol.unspecified,
    this.state = '',
    this.createdAt = 0,
    this.lastSeen = 0,
    this.packetCount = 0,
    this.byteCount = 0,
  });

  final String srcAddr;
  final String dstAddr;
  final AclProtocol protocol;
  final String state;
  final int createdAt;
  final int lastSeen;
  final int packetCount;
  final int byteCount;

  factory AclConnTrackEntry.fromJson(Map<String, Object?> json) =>
      AclConnTrackEntry(
        srcAddr: _formatSocketAddr(json['src_addr']),
        dstAddr: _formatSocketAddr(json['dst_addr']),
        protocol:
            AclProtocol.tryParse(json['protocol']) ?? AclProtocol.unspecified,
        state: _parseState(json['state']),
        createdAt: _parseInt(json['created_at']),
        lastSeen: _parseInt(json['last_seen']),
        packetCount: _parseInt(json['packet_count']),
        byteCount: _parseInt(json['byte_count']),
      );

  Map<String, Object?> toJson() => {
    'src_addr': srcAddr,
    'dst_addr': dstAddr,
    'protocol': protocol.wireName,
    if (state.isNotEmpty) 'state': state,
    'created_at': createdAt,
    'last_seen': lastSeen,
    'packet_count': packetCount,
    'byte_count': byteCount,
  };
}

/// Read-only runtime ACL statistics returned by `AclManageRpcService.GetAclStats`.
final class AclStats {
  const AclStats({
    this.global = const {},
    this.rules = const [],
    this.connTrack = const [],
  });

  final Map<String, int> global;
  final List<AclRuleStat> rules;
  final List<AclConnTrackEntry> connTrack;

  bool get isEmpty => global.isEmpty && rules.isEmpty && connTrack.isEmpty;

  factory AclStats.fromJson(Map<String, Object?> json) {
    final rawRoot = json['acl_stats'];
    final root = rawRoot is Map
        ? Map<String, Object?>.from(rawRoot)
        : json;

    final rawGlobal = root['global'];
    final global = <String, int>{};
    if (rawGlobal is Map) {
      for (final entry in rawGlobal.entries) {
        global[entry.key.toString()] = _parseInt(entry.value);
      }
    }

    final rawRules = root['rules'];
    final rules = <AclRuleStat>[
      if (rawRules is List)
        for (final item in rawRules)
          if (item is Map)
            AclRuleStat.fromJson(Map<String, Object?>.from(item)),
    ];

    final rawConnTrack = root['conn_track'];
    final connTrack = <AclConnTrackEntry>[
      if (rawConnTrack is List)
        for (final item in rawConnTrack)
          if (item is Map)
            AclConnTrackEntry.fromJson(Map<String, Object?>.from(item)),
    ];

    return AclStats(global: global, rules: rules, connTrack: connTrack);
  }

  Map<String, Object?> toJson() => {
    'acl_stats': {
      'global': Map<String, int>.from(global),
      'rules': [for (final rule in rules) rule.toJson()],
      'conn_track': [for (final entry in connTrack) entry.toJson()],
    },
  };
}

int _parseInt(Object? value) => switch (value) {
  int n => n,
  String s => int.tryParse(s) ?? 0,
  _ => 0,
};

String _parseState(Object? value) => switch (value) {
  String s => s,
  1 => 'Established',
  2 => 'Related',
  3 => 'Invalid',
  _ => '',
};

String _formatSocketAddr(Object? value) {
  if (value is String) return value;
  if (value is! Map) return '';
  final port = _parseInt(value['port']);
  if (value['ipv4'] case final Object? rawV4 when rawV4 is Map) {
    final host = Peer.ipv4FromInet({'address': rawV4});
    if (host == null) return '';
    return port > 0 ? '$host:$port' : host;
  }
  if (value['ipv6'] case final Object? rawV6 when rawV6 is Map) {
    final host = Peer.ipv6FromInet({'address': rawV6});
    if (host == null) return '';
    return port > 0 ? '[$host]:$port' : host;
  }
  return '';
}
