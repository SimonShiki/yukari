import '../models/network_components.dart';

// One-line text forms of list entries, as EasyTier's command line takes them.

/// The trimmed, non-empty lines of [text].
List<String> splitLines(String text) => [
  for (final raw in text.split('\n'))
    if (raw.trim() case final line when line.isNotEmpty) line,
];

/// `cidr`, or `cidr->mapped_cidr` for a remapped network.
String formatProxyNetwork(ProxyNetwork proxy) => proxy.mappedCidr == null
    ? proxy.cidr
    : '${proxy.cidr}->${proxy.mappedCidr}';

ProxyNetwork parseProxyNetwork(String line) {
  final parts = line.split('->').map((part) => part.trim()).toList();
  return ProxyNetwork(cidr: parts.first, mappedCidr: parts.elementAtOrNull(1));
}

/// `proto://bind_address/destination_address`.
String formatPortForward(PortForward forward) =>
    '${forward.protocol}://${forward.bindAddress}/${forward.destinationAddress}';

PortForward? parsePortForward(String line) {
  final match = RegExp(r'^(tcp|udp)://([^/]+)/([^/]+)$')
      .firstMatch(line.trim());
  return match == null
      ? null
      : PortForward(
          protocol: match[1]!,
          bindAddress: match[2]!,
          destinationAddress: match[3]!,
        );
}

/// Parses port-forward lines and carries comments from matching [previous]
/// rules, consuming duplicate matches in order.
List<PortForward> parsePortForwards(
  Iterable<String> lines, {
  Iterable<PortForward> previous = const [],
}) {
  final unmatched = [...previous];
  return [
    for (final forward in lines.map(parsePortForward).nonNulls)
      _withPreviousComment(forward, unmatched),
  ];
}

PortForward _withPreviousComment(
  PortForward forward,
  List<PortForward> previous,
) {
  final match = previous.indexWhere(
    (candidate) =>
        candidate.protocol.toLowerCase() == forward.protocol.toLowerCase() &&
        candidate.bindAddress == forward.bindAddress &&
        candidate.destinationAddress == forward.destinationAddress,
  );
  return PortForward(
    protocol: forward.protocol,
    bindAddress: forward.bindAddress,
    destinationAddress: forward.destinationAddress,
    comment: match < 0 ? null : previous.removeAt(match).comment,
  );
}
