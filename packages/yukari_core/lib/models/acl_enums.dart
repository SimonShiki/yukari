/// Direction where an EasyTier ACL chain is evaluated.
enum AclChainType {
  inbound('Inbound', 1),
  outbound('Outbound', 2),
  forward('Forward', 3);

  const AclChainType(this.wireName, this.protoValue);

  final String wireName;
  final int protoValue;

  static AclChainType? tryParse(Object? value) => _tryParseEnum(
    AclChainType.values,
    value,
    (e) => e.wireName,
    (e) => e.protoValue,
  );
}

/// Action taken when an ACL rule or chain default matches a packet.
enum AclAction {
  noop('Noop', 0),
  allow('Allow', 1),
  drop('Drop', 2);

  const AclAction(this.wireName, this.protoValue);

  final String wireName;
  final int protoValue;

  static AclAction? tryParse(Object? value) => _tryParseEnum(
    AclAction.values,
    value,
    (e) => e.wireName,
    (e) => e.protoValue,
  );
}

/// Network/transport protocol matched by an ACL rule or connection track entry.
enum AclProtocol {
  unspecified('Unspecified', 0),
  tcp('TCP', 1),
  udp('UDP', 2),
  icmp('ICMP', 3),
  icmpv6('ICMPv6', 4),
  any('Any', 5);

  const AclProtocol(this.wireName, this.protoValue);

  final String wireName;
  final int protoValue;

  static AclProtocol? tryParse(Object? value) => _tryParseEnum(
    AclProtocol.values,
    value,
    (e) => e.wireName,
    (e) => e.protoValue,
  );
}

T? _tryParseEnum<T>(
  List<T> values,
  Object? raw,
  String Function(T) wireNameOf,
  int Function(T) protoValueOf,
) {
  if (raw is int) {
    for (final value in values) {
      if (protoValueOf(value) == raw) return value;
    }
    return null;
  }
  if (raw is String) {
    final normalized = raw.trim().toLowerCase();
    for (final value in values) {
      if (wireNameOf(value).toLowerCase() == normalized) return value;
    }
  }
  return null;
}
