import 'dart:io';

import 'peer.dart';

/// What EasyTier's STUN detector saw of this device: its public IP addresses
/// and how its NAT maps UDP and TCP.
final class NatProbe {
  const NatProbe({
    this.publicAddresses = const [],
    this.natType = NatType.unknown,
    this.tcpNatType = NatType.unknown,
  });

  /// Public IP addresses reported by STUN (IPv4 and/or IPv6).
  final List<String> publicAddresses;

  /// UDP NAT classification.
  final NatType natType;

  /// TCP NAT classification, or [NatType.unknown] when not probed.
  final NatType tcpNatType;

  /// Preferred public IP address: the first IPv4 address when present,
  /// otherwise the first discovered address, or null when none were found.
  String? get publicAddress {
    for (final address in publicAddresses) {
      final parsed = InternetAddress.tryParse(address);
      if (parsed?.type == InternetAddressType.IPv4) return address;
    }
    return publicAddresses.firstOrNull;
  }

  /// Parses EasyTier's `StunInfo` JSON shape.
  factory NatProbe.fromJson(Map<String, Object?> json) {
    final rawIps = json['public_ip'];
    final addresses = <String>[
      if (rawIps is List<Object?>)
        for (final entry in rawIps)
          if (entry is String && entry.trim().isNotEmpty) entry.trim(),
    ];
    return NatProbe(
      publicAddresses: List.unmodifiable(addresses),
      natType: Peer.natTypeOf(json),
      tcpNatType: Peer.tcpNatTypeOf(json),
    );
  }

  /// Serializes into EasyTier's `StunInfo` JSON shape for IPC transport.
  Map<String, Object?> toJson() => {
    'udp_nat_type': natType.index,
    'tcp_nat_type': tcpNatType.index,
    'public_ip': publicAddresses,
  };
}
