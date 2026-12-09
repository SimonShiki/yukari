import '../models/network.dart';

/// A resolved saved network entry from [NetworkStore].
final class ResolvedNetwork {
  const ResolvedNetwork({required this.id, required this.network});

  final String id;
  final Network network;
}

enum NetworkResolutionErrorKind { notFound, ambiguous }

/// Thrown when a network query cannot be uniquely resolved.
final class NetworkResolutionException implements Exception {
  const NetworkResolutionException._({
    required this.kind,
    required this.query,
    required this.candidateIds,
    required this.message,
  });

  factory NetworkResolutionException.notFound(String query) =>
      NetworkResolutionException._(
        kind: NetworkResolutionErrorKind.notFound,
        query: query,
        candidateIds: const [],
        message: 'Network not found: "$query".',
      );

  factory NetworkResolutionException.ambiguous(
    String query,
    List<String> candidateIds,
  ) => NetworkResolutionException._(
    kind: NetworkResolutionErrorKind.ambiguous,
    query: query,
    candidateIds: List.unmodifiable(candidateIds),
    message:
        'Network name "$query" matches multiple saved networks; '
        'specify an ID instead: ${candidateIds.join(', ')}.',
  );

  final NetworkResolutionErrorKind kind;
  final String query;
  final List<String> candidateIds;
  final String message;

  @override
  String toString() => message;
}

/// Resolves [query] against [networks]: prefers an exact ID match, then a
/// unique `networkName` match. Throws [NetworkResolutionException] otherwise.
ResolvedNetwork resolveNetwork(Map<String, Network> networks, String query) {
  final byId = networks[query];
  if (byId != null) return ResolvedNetwork(id: query, network: byId);

  final matches = <ResolvedNetwork>[
    for (final entry in networks.entries)
      if (entry.value.networkName == query)
        ResolvedNetwork(id: entry.key, network: entry.value),
  ];

  if (matches.length == 1) return matches.single;
  if (matches.length > 1) {
    throw NetworkResolutionException.ambiguous(query, [
      for (final m in matches) m.id,
    ]);
  }
  throw NetworkResolutionException.notFound(query);
}
