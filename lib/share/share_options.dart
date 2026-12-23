import 'package:yukari_core/models/node.dart';

import 'share_document.dart';
import 'share_self_peer.dart';

/// Whether a single-network share grants full member access or issues a guest lease.
enum ShareMode { member, guest }

/// Customizations a sender applies when building a network share.
final class ShareOptions {
  const ShareOptions({
    this.selfPeerMode = SelfPeerMode.off,
    this.selfHost,
    this.includeSelfPublicKey = true,
    this.resolvedSelfPublicKey,
    this.resolvedSelfPublicKeys = const {},
    this.excludedPeerIndices = const {},
    this.includeDns = false,
    this.includeTransport = false,
    this.includeStun = false,
    this.guestCredential,
  });

  final SelfPeerMode selfPeerMode;
  final String? selfHost;
  final bool includeSelfPublicKey;
  final String? resolvedSelfPublicKey;
  final Map<String, String> resolvedSelfPublicKeys;
  final Set<int> excludedPeerIndices;
  final bool includeDns;
  final bool includeTransport;
  final bool includeStun;
  final SharedGuestCredential? guestCredential;

  ShareOptions copyWith({
    SelfPeerMode? selfPeerMode,
    String? selfHost,
    bool? includeSelfPublicKey,
    String? resolvedSelfPublicKey,
    Map<String, String>? resolvedSelfPublicKeys,
    Set<int>? excludedPeerIndices,
    bool? includeDns,
    bool? includeTransport,
    bool? includeStun,
    SharedGuestCredential? guestCredential,
    bool clearGuestCredential = false,
  }) => ShareOptions(
    selfPeerMode: selfPeerMode ?? this.selfPeerMode,
    selfHost: selfHost ?? this.selfHost,
    includeSelfPublicKey: includeSelfPublicKey ?? this.includeSelfPublicKey,
    resolvedSelfPublicKey:
        resolvedSelfPublicKey ?? this.resolvedSelfPublicKey,
    resolvedSelfPublicKeys:
        resolvedSelfPublicKeys ?? this.resolvedSelfPublicKeys,
    excludedPeerIndices: excludedPeerIndices ?? this.excludedPeerIndices,
    includeDns: includeDns ?? this.includeDns,
    includeTransport: includeTransport ?? this.includeTransport,
    includeStun: includeStun ?? this.includeStun,
    guestCredential: clearGuestCredential
        ? null
        : (guestCredential ?? this.guestCredential),
  );
}

/// Default share options: no self-peer and no optional config groups.
const ShareOptions noShareOptions = ShareOptions();

/// Which customizations a resolved share target can offer in the UI.
final class ShareExtras {
  const ShareExtras({
    this.selfPeer = false,
    this.selfPeerNeedsHost = false,
    this.selfPeerRequired = false,
    this.selfPublicKeyAvailable = false,
    this.selfHostInvalid = false,
    this.supportsIpv6Host = true,
    this.dnsConfigs = false,
    this.transportConfigs = false,
    this.stunConfigs = false,
    this.guestModeAvailable = false,
    this.secureModeEnabled = false,
    this.selectablePeers = const [],
    this.preview,
  });

  final bool selfPeer;
  final bool selfPeerNeedsHost;
  final bool selfPeerRequired;
  final bool selfPublicKeyAvailable;
  final bool selfHostInvalid;
  final bool supportsIpv6Host;
  final bool dnsConfigs;
  final bool transportConfigs;
  final bool stunConfigs;
  final bool guestModeAvailable;
  final bool secureModeEnabled;
  final List<Node> selectablePeers;
  final ShareDocument? preview;
}

/// Extras for a target that offers no customizations (such as a node share).
const ShareExtras noShareExtras = ShareExtras();
