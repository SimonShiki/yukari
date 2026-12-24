import 'package:yukari_core/models/bookmark.dart';
import 'package:yukari_core/models/network.dart';
import 'package:yukari_core/models/network_components.dart';
import 'package:yukari_core/models/node.dart';

import 'share_configs.dart';
import 'share_document.dart';
import 'share_options.dart';
import 'share_self_peer.dart';

/// The full connection URL and public key, without local annotations.
/// Credentials in a URL require explicit handling and cannot be shared.
SharedPeer sharedPeer(Node node) {
  if (node.url.userInfo.isNotEmpty) {
    throw StateError('Node address carries credentials');
  }
  return SharedPeer(url: node.url, publicKey: node.publicKey);
}

/// The masked share document of [network]: its name, its secret, its
/// essential join configs, selected peers, and any opted-in extras.
///
/// Throws a [StateError] when the resulting peer list is empty or when a
/// node's address carries credentials.
ShareDocument shareNetwork(
  Network network, {
  ShareOptions options = noShareOptions,
  String? networkId,
}) {
  final peers = <SharedPeer>[];
  if (options.selfPeerMode != SelfPeerMode.directOnly) {
    for (var i = 0; i < network.nodes.length; i++) {
      if (!options.excludedPeerIndices.contains(i)) {
        peers.add(sharedPeer(network.nodes[i]));
      }
    }
  }
  final guest = options.guestCredential;
  if (options.selfPeerMode != SelfPeerMode.off) {
    final existingUrls = {for (final peer in peers) peer.url};
    final resolvedPublicKey =
        (networkId != null
            ? options.resolvedSelfPublicKeys[networkId]
            : null) ??
        options.resolvedSelfPublicKey;
    final selfPeers = selfPeersForShare(
      network,
      customHost: options.selfHost,
      includePublicKey: guest != null || options.includeSelfPublicKey,
      resolvedPublicKey: resolvedPublicKey,
      existingPeerUrls: existingUrls,
    );
    final remaining = shareMaxPeers - peers.length;
    if (remaining > 0) peers.addAll(selfPeers.take(remaining));
  }
  if (peers.isEmpty) {
    throw StateError('Cannot share a network without peers');
  }
  return ShareDocument(
    kind: ShareKind.network,
    name: network.networkName,
    secret: guest != null ? null : _trimmedOrNull(network.networkSecret),
    guest: guest,
    configs: configsOf(
      network,
      includeDns: options.includeDns,
      includeTransport: options.includeTransport,
      includeStun: options.includeStun,
      forceSecureMode: guest != null,
    ),
    peers: peers,
  );
}

/// The masked share document of the single node [bookmark] saves.
ShareDocument shareBookmark(Bookmark bookmark) => ShareDocument(
  kind: ShareKind.node,
  name: _sharedName(bookmark.name),
  peers: [sharedPeer(bookmark.node)],
);

/// A new local [Network] for [document], with every local setting left at
/// [Network]'s default except the configs the share carried.
Network networkFromShare(
  ShareDocument document, {
  required Iterable<String> takenNames,
}) {
  final name = document.name;
  if (document.kind != ShareKind.network || name == null) {
    throw ArgumentError.value(document, 'document', 'Not a network share');
  }
  final network = Network()
    ..networkName = _uniqueName(name, takenNames)
    ..networkSecret = document.secret
    ..nodes = [for (final peer in document.peers) _nodeFromPeer(peer)];
  if (document.configs case final configs?) applyConfigs(network, configs);
  if (document.guest case final guest?) {
    // Guest shares never carry the network secret; authenticate using the
    // issued credential private key instead. addSharedNetwork derives
    // localPublicKey automatically.
    network
      ..networkSecret = null
      ..secureMode = SecureMode(
        enabled: true,
        localPrivateKey: guest.privateKey,
      );
  }
  return network;
}

/// A new local [Bookmark] for the single node [document] shares, saved under
/// [id], under the shared name or the peer's host when the share carries none.
Bookmark bookmarkFromShare(ShareDocument document, {required String id}) {
  if (document.kind != ShareKind.node) {
    throw ArgumentError.value(document, 'document', 'Not a node share');
  }
  final peer = document.peers.single;
  return Bookmark(
    id: id,
    node: _nodeFromPeer(peer),
    name: document.name ?? peer.url.host,
  );
}

Node _nodeFromPeer(SharedPeer peer) =>
    Node(name: peer.address, url: peer.url, publicKey: peer.publicKey);

String _uniqueName(String name, Iterable<String> takenNames) {
  final taken = takenNames.toSet();
  if (!taken.contains(name)) return name;
  var suffix = 2;
  while (taken.contains('$name ($suffix)')) {
    suffix++;
  }
  return '$name ($suffix)';
}

String? _trimmedOrNull(String? value) {
  final text = value?.trim();
  return text == null || text.isEmpty ? null : text;
}

String? _sharedName(String? name) {
  final text = _trimmedOrNull(name);
  if (text == null || text.length <= shareMaxNameLength) return text;
  final last = text.codeUnitAt(shareMaxNameLength - 1);
  final end = last >= 0xD800 && last <= 0xDBFF
      ? shareMaxNameLength - 1
      : shareMaxNameLength;
  return text.substring(0, end).trimRight();
}
