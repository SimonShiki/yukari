import 'package:yukari_core/models/bookmark.dart';
import 'package:yukari_core/models/network.dart';

import '../constants/builtin_bookmarks.dart';
import '../signals/bookmarks.dart' as saved;
import '../signals/networks.dart' as networks;
import 'share_bundle.dart';
import 'share_configs.dart';
import 'share_document.dart';
import 'share_masking.dart';
import 'share_options.dart';
import 'share_self_peer.dart';

/// Why there is no shareable document for a target.
enum ShareUnavailableReason {
  networkMissing,
  bookmarkMissing,
  networkWithoutPeers,
  unsupported,
}

/// The documents to share, the extras they can offer, or why the sender
/// has nothing to share.
typedef ShareTarget = ({
  List<ShareDocument> documents,
  ShareUnavailableReason? reason,
  ShareExtras extras,
});

/// Re-resolves a target for the options the sender picked.
typedef ShareResolver = ShareTarget Function(ShareOptions options);

/// The documents stored under [ids] with [options] applied, or why the sender
/// has nothing to share.
ShareTarget resolveShareItems(
  ShareKind kind,
  List<String> ids, {
  ShareOptions options = noShareOptions,
}) {
  if (ids.isEmpty) return _unavailable(_missingFor(kind));

  if (kind == ShareKind.network) {
    return _resolveNetworks(ids, options);
  }

  final available = [...builtinBookmarks, ...saved.bookmarks.peek()];
  final resolved = <Bookmark>[];
  for (final id in ids) {
    final bookmark = available.where((item) => item.id == id).firstOrNull;
    if (bookmark == null) {
      return _unavailable(ShareUnavailableReason.bookmarkMissing);
    }
    resolved.add(bookmark);
  }
  return _validated(
    () => [for (final bookmark in resolved) shareBookmark(bookmark)],
    noShareExtras,
  );
}

ShareTarget _resolveNetworks(List<String> ids, ShareOptions options) {
  final resolved = <Network>[];
  final single = ids.length == 1;
  var selfPeer = false;
  var selfPublicKeyAvailable = false;
  var dnsConfigs = false;
  var transportConfigs = false;
  var stunConfigs = false;

  for (final id in ids) {
    final network = networks.latestNetwork(id);
    if (network == null) {
      return _unavailable(ShareUnavailableReason.networkMissing);
    }
    final canSelf = single
        ? canOfferSelfPeer(network)
        : dialableListenersOf(network).isNotEmpty;
    if (network.nodes.isEmpty && !canSelf) {
      return _unavailable(ShareUnavailableReason.networkWithoutPeers);
    }
    resolved.add(network);
    selfPeer = selfPeer || canSelf;
    selfPublicKeyAvailable =
        selfPublicKeyAvailable || hasUsablePublicKeySource(network);
    dnsConfigs = dnsConfigs || hasDnsConfigs(network);
    transportConfigs = transportConfigs || hasTransportConfigs(network);
    stunConfigs = stunConfigs || hasStunConfigs(network);
  }

  final singleNetwork = single ? resolved.single : null;
  final selfPeerRequired = singleNetwork != null && singleNetwork.nodes.isEmpty;
  final selfPeerNeedsHost =
      singleNetwork != null &&
      dialableListenersOf(singleNetwork).isEmpty &&
      wildcardListenersOf(singleNetwork).isNotEmpty;

  // A network requiring a self-peer (0-peer or directOnly) with only wildcard
  // listeners needs a host from the user before a QR can be encoded.
  final needsHostNow =
      selfPeerNeedsHost &&
      (selfPeerRequired || options.selfPeerMode == SelfPeerMode.directOnly) &&
      (options.selfHost?.trim().isEmpty ?? true);

  ShareDocument? preview;
  if (needsHostNow) {
    final trimmedSecret = singleNetwork.networkSecret?.trim();
    preview = ShareDocument(
      kind: ShareKind.network,
      name: singleNetwork.networkName,
      secret: trimmedSecret == null || trimmedSecret.isEmpty
          ? null
          : trimmedSecret,
      configs: configsOf(
        singleNetwork,
        includeDns: options.includeDns,
        includeTransport: options.includeTransport,
        includeStun: options.includeStun,
      ),
      peers: const [],
    );
  }

  final extras = ShareExtras(
    selfPeer: selfPeer,
    selfPeerNeedsHost: selfPeerNeedsHost,
    selfPeerRequired: selfPeerRequired,
    selfPublicKeyAvailable: selfPublicKeyAvailable,
    dnsConfigs: dnsConfigs,
    transportConfigs: transportConfigs,
    stunConfigs: stunConfigs,
    selectablePeers: singleNetwork != null && singleNetwork.nodes.length > 1
        ? List.unmodifiable(singleNetwork.nodes)
        : const [],
    preview: preview,
  );

  if (needsHostNow) {
    return (documents: const <ShareDocument>[], reason: null, extras: extras);
  }

  return _validated(
    () => [
      for (final network in resolved)
        shareNetwork(
          network,
          options:
              network.nodes.isEmpty && options.selfPeerMode == SelfPeerMode.off
              ? options.copyWith(selfPeerMode: SelfPeerMode.directOnly)
              : options,
        ),
    ],
    extras,
  );
}

/// The share target stored under [id].
ShareTarget resolveShareTarget(
  ShareKind kind,
  String id, {
  ShareOptions options = noShareOptions,
}) => resolveShareItems(kind, [id], options: options);

ShareUnavailableReason _missingFor(ShareKind kind) => switch (kind) {
  ShareKind.network => ShareUnavailableReason.networkMissing,
  ShareKind.node => ShareUnavailableReason.bookmarkMissing,
};

ShareTarget _unavailable(ShareUnavailableReason reason) =>
    (documents: const <ShareDocument>[], reason: reason, extras: noShareExtras);

ShareTarget _validated(
  List<ShareDocument> Function() build,
  ShareExtras extras,
) {
  try {
    final documents = build();
    final decoded = decodeShareItems(encodeShareItems(documents));
    if (decoded.length != documents.length) {
      return _unavailable(ShareUnavailableReason.unsupported);
    }
    return (documents: documents, reason: null, extras: extras);
  } on StateError {
    return _unavailable(ShareUnavailableReason.unsupported);
  } on FormatException {
    return _unavailable(ShareUnavailableReason.unsupported);
  } on ArgumentError {
    return _unavailable(ShareUnavailableReason.unsupported);
  }
}
