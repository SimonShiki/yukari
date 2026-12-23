part of 'network_editor_controller.dart';

/// Staging, discarding, and scoped restart for a running network's edits.
extension NetworkEditorApply on NetworkEditorController {
  /// Discards unapplied or invalid form edits: for running networks, restores
  /// the saved configuration; for stopped networks, remounts forms from the
  /// accepted working copy so any invalid field text is wiped.
  void discard() {
    if (_disposed || applying.peek()) return;
    if (!isRunning.peek()) {
      resetRevision.value = resetRevision.peek() + 1;
      return;
    }
    final savedNetwork = stored.networks.peek()[id];
    if (savedNetwork == null) return;
    final restored = savedNetwork.copy();
    batch(() {
      working.value = restored;
      nodes.value = List.unmodifiable(restored.nodes);
      listeners.value = List.unmodifiable(restored.listeners);
      mappedListeners.value = List.unmodifiable(restored.mappedListeners);
      dnsZones.value = List.unmodifiable(restored.dns?.zones ?? const []);
      aclDeclaredGroups.value = declaredAclGroupsOf(restored.acl);
      vpnPortalClients.value = List.unmodifiable(
        restored.vpnPortal?.clients ?? const [],
      );
      resetRevision.value = resetRevision.peek() + 1;
    });
  }

  /// Applies staged edits using hot-patch/local-only when supported, otherwise
  /// falls back to [saveAndRestart].
  Future<bool> applyChanges() async {
    if (_disposed || applying.peek()) return false;
    final next = working.peek();
    final previous = stored.networks.peek()[id];
    if (next == null || previous == null) return false;
    if (!hasPendingChanges.peek()) return true;

    final activeBackend = _backend.peek();
    if (!isRunning.peek()) {
      _applyingHot = false;
      applying.value = true;
      try {
        return await _persist(next);
      } finally {
        if (!_disposed) applying.value = false;
      }
    }

    final kind = pendingApplyKind.peek();
    if (kind != NetworkApplyKind.localOnly &&
        kind != NetworkApplyKind.hotPatch) {
      return saveAndRestart();
    }

    _applyingHot = true;
    applying.value = true;
    try {
      if (!await _persist(next)) return false;

      try {
        await activeBackend.patchConfig(id, previous, next);
      } catch (error) {
        try {
          await stored.updateNetwork(id, previous.copy());
        } catch (_) {}
        if (!_disposed) {
          showMessage(
            l10n.value.controllerNetworkPatch(next.networkName, '$error'),
          );
        }
        return false;
      }

      try {
        await running.refreshInstances(activeBackend);
      } catch (_) {}
      return true;
    } finally {
      if (!_disposed) applying.value = false;
    }
  }

  /// Persists staged edits and restarts only this network when running.
  Future<bool> saveAndRestart() async {
    if (_disposed || applying.peek()) return false;
    final next = working.peek();
    final previous = stored.networks.peek()[id];
    if (next == null || previous == null) return false;
    if (!hasPendingChanges.peek()) return true;

    final activeBackend = _backend.peek();
    if (!isRunning.peek()) {
      _applyingHot = false;
      applying.value = true;
      try {
        return await _persist(next);
      } finally {
        if (!_disposed) applying.value = false;
      }
    }

    if (!await ensureTunAccess(
          activeBackend,
          next,
          onElevationRequired: showTunPermissionWarning,
        ) ||
        _disposed) {
      return false;
    }

    _applyingHot = false;
    applying.value = true;
    try {
      if (!await _persist(next)) return false;

      try {
        await activeBackend.stop([id]);
        running.forgetInstances([id]);
      } catch (error) {
        try {
          await stored.updateNetwork(id, previous.copy());
        } catch (_) {}
        if (!_disposed) {
          showMessage(
            l10n.value.controllerNetworkStop(next.networkName, '$error'),
          );
        }
        return false;
      }

      clearInstanceLogs(id);
      var started = false;
      try {
        await activeBackend.start(id, next);
        started = true;
      } catch (error) {
        if (!_disposed) {
          showMessage(
            l10n.value.controllerNetworkRun(next.networkName, '$error'),
          );
        }
      }

      try {
        await running.refreshInstances(activeBackend);
      } catch (_) {}
      return started;
    } finally {
      if (!_disposed) applying.value = false;
    }
  }

  Future<bool> _persist(Network next) async {
    try {
      await stored.updateNetwork(id, next.copy());
      return true;
    } catch (error) {
      if (!_disposed) showMessage(l10n.value.controllerSave('$error'));
      return false;
    }
  }
}
