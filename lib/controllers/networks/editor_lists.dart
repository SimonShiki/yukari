part of 'network_editor_controller.dart';

/// The working copy's lists, edited in place: the initial peers, the picked
/// bookmarks and the two listener lists.
extension NetworkEditorLists on NetworkEditorController {
  /// Lists the bookmarks whose nodes are not already peers.
  List<Bookmark> peerBookmarkOptions({required bool sharedOnly}) {
    final present = nodes.peek().map(nodeIdentity).toSet();
    return [
      for (final bookmark in sharedOnly ? sharedBookmarks : pickableBookmarks)
        if (!present.contains(nodeIdentity(bookmark.node))) bookmark,
    ];
  }

  /// Updates the published subnets and retains each unchanged CIDR's allow list.
  void setProxyNetworks(List<String> lines) => update((network) {
    final existing = network.proxyNetworks;
    network.proxyNetworks = [
      for (final line in lines) _keepAllow(parseProxyNetwork(line), existing),
    ];
  });

  static ProxyNetwork _keepAllow(
    ProxyNetwork proxy,
    List<ProxyNetwork> existing,
  ) {
    for (final entry in existing) {
      if (entry.cidr == proxy.cidr) {
        proxy.allow = entry.allow;
        break;
      }
    }
    return proxy;
  }

  /// First non-conflicting port >= 11010 for a new local listener.
  int nextLocalListenerPort() => nextAvailableListenerPort([
    ?working.peek(),
    ...stored.latestNetworks(exceptId: id),
  ]);

  /// Localized conflict description for a local listener [candidate], or null.
  String? localListenerConflict(String candidate, {String? replacing}) {
    final conflict = findListenerConflict(
      candidate,
      currentNetwork: working.peek(),
      otherNetworks: stored.latestNetworks(exceptId: id),
      replacing: replacing,
    );
    if (conflict == null) return null;
    return switch (conflict.networkName) {
      final otherName? => l10n.value.validationListenerConflictOther(otherName),
      null => l10n.value.validationListenerConflictSelf,
    };
  }

  /// Adds a listener, or replaces [previous] at its position.
  void setListener(ListenerList list, String listener, {String? previous}) {
    update((network) {
      if (list == ListenerList.local) {
        final values = [...network.listeners];
        final index = previous == null ? -1 : values.indexOf(previous);
        if (index < 0) {
          values.add(listener);
        } else {
          values[index] = listener;
        }
        network.listeners = values;
      } else {
        final next = Uri.parse(listener);
        final prevUri = previous == null ? null : Uri.parse(previous);
        final values = [...network.mappedListeners];
        final index = prevUri == null ? -1 : values.indexOf(prevUri);
        if (index < 0) {
          values.add(next);
        } else {
          values[index] = next;
        }
        network.mappedListeners = values;
      }
    });
    _syncShown(list);
  }

  /// Removes [listener] from [list].
  void removeListener(ListenerList list, String listener) {
    update((network) {
      if (list == ListenerList.local) {
        network.listeners = [
          for (final value in network.listeners)
            if (value != listener) value,
        ];
      } else {
        final target = Uri.parse(listener);
        network.mappedListeners = [
          for (final value in network.mappedListeners)
            if (value != target) value,
        ];
      }
    });
    _syncShown(list);
  }

  /// Adds [peer], or replaces the peer stored under [previousName] at its
  /// position: an edit may change the name itself. Without [previousName], a
  /// peer with the same name is replaced.
  void setPeer(Node peer, {String? previousName}) {
    update((network) {
      final peers = [...network.nodes];
      final name = previousName ?? peer.name;
      final index = peers.indexWhere((existing) => existing.name == name);
      if (index < 0) {
        peers.add(peer);
      } else {
        peers[index] = peer;
      }
      network.nodes = peers;
    });
    nodes.value = List.unmodifiable(working.peek()!.nodes);
  }

  /// Removes the peer stored under [name].
  void removePeer(String name) {
    update(
      (network) => network.nodes = [
        for (final peer in network.nodes)
          if (peer.name != name) peer,
      ],
    );
    nodes.value = List.unmodifiable(working.peek()!.nodes);
  }

  /// Adds [picked] as initial peers, as copies.
  void addBookmarks(Iterable<Bookmark> picked) {
    update((network) {
      final peers = [...network.nodes];
      for (final bookmark in picked) {
        if (peers.any((peer) => sameNode(peer, bookmark.node))) continue;
        peers.add(copyNodeForNetwork(bookmark.node, peers));
      }
      network.nodes = peers;
    });
    nodes.value = List.unmodifiable(working.peek()!.nodes);
  }

  void _syncShown(ListenerList list) {
    final network = working.peek()!;
    if (list == ListenerList.local) {
      listeners.value = List.unmodifiable(network.listeners);
    } else {
      mappedListeners.value = List.unmodifiable(network.mappedListeners);
    }
  }
}
