import 'package:yukari_core/models/network_components.dart';

/// Read-only lease metadata attached to an online or unmatched credential.
final class PeerLeaseInfo {
  PeerLeaseInfo({
    required this.credentialId,
    required this.expiryUnix,
    List<String> groups = const [],
    this.allowRelay = false,
    List<String> allowedProxyCidrs = const [],
    this.reusable = true,
  }) : groups = List.unmodifiable(groups),
       allowedProxyCidrs = List.unmodifiable(allowedProxyCidrs);

  factory PeerLeaseInfo.fromCredential(ManagedCredential credential) =>
      PeerLeaseInfo(
        credentialId: credential.id,
        expiryUnix: credential.expiryUnix,
        groups: credential.groups,
        allowRelay: credential.allowRelay,
        allowedProxyCidrs: credential.allowedProxyCidrs,
        reusable: credential.reusable,
      );

  final String credentialId;
  final int expiryUnix;
  final List<String> groups;
  final bool allowRelay;
  final List<String> allowedProxyCidrs;
  final bool reusable;

  bool get isPermanent => expiryUnix == 0;

  DateTime? get expiresAt => isPermanent
      ? null
      : DateTime.fromMillisecondsSinceEpoch(expiryUnix * 1000, isUtc: true);

  Duration? remainingAt(DateTime now) => expiresAt?.difference(now.toUtc());

  bool isExpiredAt(DateTime now) => switch (remainingAt(now)) {
    final d? => d <= Duration.zero,
    null => false,
  };

  bool isExpiringSoonAt(DateTime now) => switch (remainingAt(now)) {
    final d? => d > Duration.zero && d < const Duration(hours: 1),
    null => false,
  };
}
