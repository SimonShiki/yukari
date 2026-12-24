import '../models/models.dart';
import 'listener_conflicts.dart';

/// A structured local port/binding conflict detected within a network or
/// between two saved networks.
final class NetworkPortConflict {
  const NetworkPortConflict({
    this.networkId,
    this.networkName,
    required this.source,
    required this.binding,
    this.conflictWithNetworkId,
    this.conflictWithNetworkName,
    required this.conflictWithSource,
  });

  final String? networkId;
  final String? networkName;
  final String source;
  final String binding;
  final String? conflictWithNetworkId;
  final String? conflictWithNetworkName;
  final String conflictWithSource;

  bool get isSelfConflict => conflictWithNetworkId == networkId;

  Map<String, Object?> toJson() => {
    if (networkId != null) 'networkId': networkId,
    if (networkName != null) 'networkName': networkName,
    'source': source,
    'binding': binding,
    if (conflictWithNetworkId != null)
      'conflictWithNetworkId': conflictWithNetworkId,
    if (conflictWithNetworkName != null)
      'conflictWithNetworkName': conflictWithNetworkName,
    'conflictWithSource': conflictWithSource,
  };
}

/// Audits all local bindings of [network] for self-conflicts and conflicts
/// against [otherNetworks] (skipping [networkId] if present).
List<NetworkPortConflict> auditNetworkPortConflicts(
  Network network, {
  String? networkId,
  Map<String, Network> otherNetworks = const {},
}) {
  final conflicts = <NetworkPortConflict>[];
  final bindings = localBindingsOf(network);

  for (var i = 0; i < bindings.length; i++) {
    for (var j = i + 1; j < bindings.length; j++) {
      final a = bindings[i];
      final b = bindings[j];
      if (bindingsConflict(a, b)) {
        conflicts.add(
          NetworkPortConflict(
            networkId: networkId,
            networkName: network.networkName,
            source: a.source,
            binding: a.formatted,
            conflictWithNetworkId: networkId,
            conflictWithNetworkName: network.networkName,
            conflictWithSource: b.source,
          ),
        );
      }
    }
  }

  for (final entry in otherNetworks.entries) {
    if (networkId != null && entry.key == networkId) continue;
    final otherBindings = localBindingsOf(entry.value);
    for (final a in bindings) {
      for (final b in otherBindings) {
        if (bindingsConflict(a, b)) {
          conflicts.add(
            NetworkPortConflict(
              networkId: networkId,
              networkName: network.networkName,
              source: a.source,
              binding: a.formatted,
              conflictWithNetworkId: entry.key,
              conflictWithNetworkName: entry.value.networkName,
              conflictWithSource: b.source,
            ),
          );
        }
      }
    }
  }

  return conflicts;
}

/// Audits all [networks] for self-conflicts and cross-network conflicts,
/// deduplicating symmetric cross-network pairs.
List<NetworkPortConflict> auditAllPortConflicts(Map<String, Network> networks) {
  final conflicts = <NetworkPortConflict>[];
  final entries = networks.entries.toList(growable: false);

  for (var i = 0; i < entries.length; i++) {
    final current = entries[i];
    final self = auditNetworkPortConflicts(
      current.value,
      networkId: current.key,
    );
    conflicts.addAll(self);

    final remaining = <String, Network>{
      for (var j = i + 1; j < entries.length; j++)
        entries[j].key: entries[j].value,
    };
    if (remaining.isNotEmpty) {
      conflicts.addAll(
        auditNetworkPortConflicts(
          current.value,
          networkId: current.key,
          otherNetworks: remaining,
        ).where((c) => c.conflictWithNetworkId != current.key),
      );
    }
  }

  return conflicts;
}
