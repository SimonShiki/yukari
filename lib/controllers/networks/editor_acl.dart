part of 'network_editor_controller.dart';

/// ACL configuration and ACL-linked VPN Portal client helpers.
extension NetworkEditorAcl on NetworkEditorController {
  /// Summary primitive (`chains`, `rules`, `groups`) for [AdvancedAccessSection].
  ReadonlySignal<({int chains, int rules, int groups})?> get aclSummary =>
      select('acl.summary', (n) => aclSummaryOf(n.acl), null);

  /// Replaces the draft network's ACL configuration and syncs group suggestions.
  void setAcl(AclConfig? value) {
    update((n) => n.acl = value?.copy());
    _syncAclGroups();
  }

  /// Adds [client] to the VPN portal, or replaces the client at [index].
  void setVpnPortalClient(VpnPortalClient client, {int? index}) {
    update((n) {
      final portal = n.vpnPortal ??= VpnPortal(
        wireguardListen: '0.0.0.0:22022',
      );
      final clients = [
        for (final item in portal.clients)
          VpnPortalClient.fromJson(item.toJson()),
      ];
      final copy = VpnPortalClient.fromJson(client.toJson());
      if (index == null || index < 0 || index >= clients.length) {
        clients.add(copy);
      } else {
        clients[index] = copy;
      }
      portal.clients = clients;
    });
    _syncVpnPortalClients();
  }

  /// Removes the VPN portal client at [index].
  void removeVpnPortalClient(int index) {
    update((n) {
      final portal = n.vpnPortal;
      if (portal == null || index < 0 || index >= portal.clients.length) return;
      final clients = [
        for (final item in portal.clients)
          VpnPortalClient.fromJson(item.toJson()),
      ]..removeAt(index);
      portal.clients = clients;
    });
    _syncVpnPortalClients();
  }

  void _syncAclGroups() {
    if (_disposed) return;
    final next = declaredAclGroupsOf(working.peek()?.acl);
    if (!listEquals(aclDeclaredGroups.peek(), next)) {
      aclDeclaredGroups.value = next;
    }
  }

  void _syncVpnPortalClients() {
    if (_disposed) return;
    vpnPortalClients.value = List.unmodifiable(
      working.peek()?.vpnPortal?.clients ?? const [],
    );
  }
}
