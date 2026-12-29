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

typedef _NetworkBindings = (String?, Network, List<LocalBinding>);

NetworkPortConflict _conflict(
  String? networkId,
  Network network,
  LocalBinding a,
  String? otherId,
  Network other,
  LocalBinding b,
) => NetworkPortConflict(
  networkId: networkId,
  networkName: network.networkName,
  source: a.source,
  binding: a.formatted,
  conflictWithNetworkId: otherId,
  conflictWithNetworkName: other.networkName,
  conflictWithSource: b.source,
);

List<NetworkPortConflict> _auditBindings(
  _NetworkBindings current,
  Iterable<_NetworkBindings> others,
) {
  final (id, net, bindings) = current;
  return [
    for (var i = 0; i < bindings.length; i++)
      for (var j = i + 1; j < bindings.length; j++)
        if (bindingsConflict(bindings[i], bindings[j]))
          _conflict(id, net, bindings[i], id, net, bindings[j]),
    for (final (otherId, other, otherBindings) in others)
      for (final a in bindings)
        for (final b in otherBindings)
          if (bindingsConflict(a, b)) _conflict(id, net, a, otherId, other, b),
  ];
}

/// Audits all local bindings of [network] for self-conflicts and conflicts
/// against [otherNetworks] (skipping [networkId] if present).
List<NetworkPortConflict> auditNetworkPortConflicts(
  Network network, {
  String? networkId,
  Map<String, Network> otherNetworks = const {},
}) => _auditBindings(
  (networkId, network, localBindingsOf(network)),
  [
    for (final e in otherNetworks.entries)
      if (networkId == null || e.key != networkId)
        (e.key, e.value, localBindingsOf(e.value)),
  ],
);

/// Audits all [networks] for self-conflicts and cross-network conflicts,
/// deduplicating symmetric cross-network pairs.
List<NetworkPortConflict> auditAllPortConflicts(Map<String, Network> networks) {
  final entries = [
    for (final e in networks.entries)
      (e.key, e.value, localBindingsOf(e.value)),
  ];
  return [
    for (var i = 0; i < entries.length; i++)
      ..._auditBindings(entries[i], entries.skip(i + 1)),
  ];
}
