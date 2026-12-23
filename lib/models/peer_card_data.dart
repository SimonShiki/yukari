import 'package:material_ui/material_ui.dart';
import 'package:yukari_core/models/network_components.dart';
import 'package:yukari_core/models/node.dart';
import 'package:yukari_core/models/peer.dart';

import '../l10n/l10n.dart';
import '../utils/credential_format.dart';
import 'peer_lease_info.dart';

export 'peer_lease_info.dart';

enum PeerTagTone { neutral, positive, caution }

/// A labeled fact about a peer, explained further by [description].
class PeerTag {
  const PeerTag(this.icon, this.label, this.description, [this.tone]);

  final IconData icon;
  final String label;
  final String description;
  final PeerTagTone? tone;
}

class PeerCardData {
  const PeerCardData({
    required this.id,
    required this.hostname,
    required this.latencyMs,
    required this.protocols,
    required this.connectionStatus,
    required this.connectionType,
    this.virtualIpv4,
    this.virtualIpv6,
    this.tags = const [],
    this.isSelf = false,
    this.lease,
  });

  final String id;
  final String hostname;
  final int? latencyMs;
  final List<String> protocols;
  final String connectionStatus;
  final PeerConnectionType connectionType;
  final String? virtualIpv4;
  final String? virtualIpv6;
  final List<PeerTag> tags;

  /// Whether this is the local node rather than a remote peer.
  final bool isSelf;

  /// Matched managed credential metadata when this peer authenticated with one.
  final PeerLeaseInfo? lease;

  factory PeerCardData.fromPeer(
    Peer peer,
    AppLocalizations l10n, {
    ManagedCredential? credential,
    DateTime? now,
  }) {
    final lease = credential == null
        ? null
        : PeerLeaseInfo.fromCredential(credential);
    final identityTag = lease == null
        ? _identityTag(peer.identityType, l10n)
        : buildLeaseTag(lease, l10n, now ?? DateTime.now());
    return PeerCardData(
      id: peer.id,
      hostname: peer.hostname,
      latencyMs: peer.latency == null ? null : peer.latency! ~/ 1000,
      protocols: peer.protocols.map<String>(_formatProtocol).toList(),
      connectionStatus: _formatConnectionType(peer.connectionType, l10n),
      connectionType: peer.connectionType,
      virtualIpv4: peer.virtualIpv4,
      virtualIpv6: peer.virtualIpv6,
      lease: lease,
      tags: [
        ?identityTag,
        ?_securityTag(peer.secureAuthLevel, l10n),
        ?_fecTag(peer, l10n),
      ],
    );
  }

  /// The local node, whose connection details do not apply.
  factory PeerCardData.fromSelf(Peer self, AppLocalizations l10n) =>
      PeerCardData(
        id: self.id,
        hostname: self.hostname,
        latencyMs: null,
        protocols: const [],
        connectionStatus: l10n.peerLocal,
        connectionType: PeerConnectionType.local,
        virtualIpv4: self.virtualIpv4,
        virtualIpv6: self.virtualIpv6,
        isSelf: true,
      );

  static PeerTag? _fecTag(Peer peer, AppLocalizations l10n) {
    if (!peer.fecActive) return null;
    return PeerTag(
      Icons.healing_rounded,
      l10n.peerFec,
      peer.fecRecovered > 0
          ? l10n.peerFecRecoveredDescription(peer.fecRecovered)
          : l10n.peerFecDescription,
      PeerTagTone.positive,
    );
  }

  // Admins, which hold the network secret, are the usual case.
  static PeerTag? _identityTag(IdentityType type, AppLocalizations l10n) =>
      switch (type) {
        IdentityType.admin => null,
        IdentityType.credential => PeerTag(
          Icons.key_rounded,
          l10n.peerCredential,
          l10n.peerCredentialDescription,
        ),
        IdentityType.sharedNode => PeerTag(
          Icons.public_rounded,
          l10n.peerSharedNode,
          l10n.peerSharedNodeDescription,
        ),
      };

  // Without secure mode there is no handshake to report on.
  static PeerTag? _securityTag(SecureAuthLevel level, AppLocalizations l10n) =>
      switch (level) {
        SecureAuthLevel.none => null,
        SecureAuthLevel.encryptedUnauthenciated => PeerTag(
          Icons.lock_open_rounded,
          l10n.peerUnverified,
          l10n.peerUnverifiedDescription,
          PeerTagTone.caution,
        ),
        SecureAuthLevel.peerVerified => PeerTag(
          Icons.lock_rounded,
          l10n.peerKeyVerified,
          l10n.peerKeyVerifiedDescription,
          PeerTagTone.positive,
        ),
        SecureAuthLevel.networkSecretConfirmed => PeerTag(
          Icons.verified_user_rounded,
          l10n.peerSecretVerified,
          l10n.peerSecretVerifiedDescription,
          PeerTagTone.positive,
        ),
      };

  static String _formatProtocol(NodeProtocol protocol) {
    return protocol.name.toUpperCase();
  }

  static String _formatConnectionType(
    PeerConnectionType type,
    AppLocalizations l10n,
  ) {
    return switch (type) {
      PeerConnectionType.local => l10n.peerLocal,
      PeerConnectionType.direct => 'P2P',
      PeerConnectionType.relay => l10n.peerRelay,
    };
  }

  /// Highlights good and poor latency with color roles, not blends.
  Color getLatencyColor(ColorScheme colors) {
    if (latencyMs == null) return colors.onSurfaceVariant;
    if (latencyMs! < 100) return colors.tertiary;
    if (latencyMs! < 300) return colors.onSurfaceVariant;
    return colors.error;
  }
}
