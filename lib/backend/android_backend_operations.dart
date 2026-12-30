part of 'android_backend.dart';

extension _AndroidBackendOperations on AndroidBackend {
  Future<T> _runVpnOp<T>(Future<T> Function() action) {
    final next = _vpnQueue.then((_) => action(), onError: (_) => action());
    _vpnQueue = next.then<void>((_) {}, onError: (_) {});
    return next;
  }

  List<String> _orderedMemberIds() {
    final ordered = <String>[];
    final seen = <String>{};
    for (final name in _vpnState?.attachedIds ?? const <String>[]) {
      if (_tunMembers.containsKey(name) && seen.add(name)) {
        ordered.add(name);
      }
    }
    for (final name in _tunMembers.keys) {
      if (seen.add(name)) {
        ordered.add(name);
      }
    }
    return ordered;
  }

  void _clearVpnState() {
    _vpnState = null;
    _dirty = false;
  }

  Future<void> _stopActiveVpn() async {
    if (_vpnState == null) return;
    await _detachAllQuietly();
    // Keep _vpnState non-null until stop() succeeds so a later retry or
    // dispose() still releases a live VPN service.
    await _vpn.stop();
    _clearVpnState();
  }

  Future<void> _reconcileQuietly() async {
    try {
      await _reconcile();
    } catch (_) {
      // Keep the surviving interface attached and retry on a later poll.
    }
  }

  Future<void> _reconcile({
    AppProxyConfig? appProxy,
    String? requiredId,
  }) async {
    if (_tunMembers.isEmpty) {
      await _stopActiveVpn();
      return;
    }

    final tunConfig = await getMobileTunConfig(_orderedMemberIds());
    if (requiredId != null) {
      if (tunConfig.rejectedErrorFor(requiredId) case final error?) {
        throw StateError(error);
      }
    }
    if (tunConfig.addresses.isEmpty) {
      await _stopActiveVpn();
      return;
    }

    final effectiveProxy = appProxy ?? _appProxy();
    final desired = buildAndroidVpnConfig(
      tunConfig,
      _tunMembers,
      appProxy: effectiveProxy,
    );
    if (_vpnState case final active?
        when active.config.sameTunnelConfigAs(desired) && !_dirty) {
      return;
    }

    await _applyVpn(
      desired,
      tunConfig.instanceNames,
      appProxy: effectiveProxy,
      requiredId: requiredId,
    );
  }

  Future<void> _applyVpn(
    AndroidVpnConfig desired,
    List<String> targetIds, {
    required AppProxyConfig appProxy,
    String? requiredId,
  }) async {
    final previous = _vpnState;
    if (previous != null) {
      await _detachAllQuietly();
    }

    int? establishedFd;
    try {
      final fd = establishedFd = await _startVpn(desired);
      final actual = await attachMobileTunFd(fd, targetIds);
      if (requiredId != null) {
        if (actual.rejectedErrorFor(requiredId) case final error?) {
          throw StateError(error);
        }
      }
      if (actual.instanceNames.isEmpty) {
        throw StateError('No mobile TUN member was attached');
      }
      _vpnState = (
        config: desired,
        fd: fd,
        attachedIds: [...actual.instanceNames],
      );
      _dirty = !buildAndroidVpnConfig(
        actual,
        _tunMembers,
        appProxy: appProxy,
      ).sameTunnelConfigAs(desired);
    } catch (_) {
      _dirty = true;
      if (establishedFd == null) {
        if (previous != null) {
          await _attachQuietly(previous.fd, previous.attachedIds);
          _vpnState = previous;
        } else {
          await _stopVpnQuietly();
          _clearVpnState();
        }
        rethrow;
      }

      await _detachAllQuietly();
      if (previous == null) {
        await _stopVpnQuietly();
        _clearVpnState();
        rethrow;
      }
      if (previous.config == desired) {
        try {
          await _restoreAttachedVpn(
            establishedFd,
            desired,
            previous.attachedIds,
            isDirty: (restoredCount) =>
                restoredCount != previous.attachedIds.length,
          );
        } catch (_) {
          await _detachAllQuietly();
          await _stopVpnQuietly();
          _clearVpnState();
        }
        rethrow;
      }

      int? rollbackFd;
      try {
        rollbackFd = await _startVpn(previous.config);
        await _restoreAttachedVpn(
          rollbackFd,
          previous.config,
          previous.attachedIds,
          isDirty: (_) => false,
        );
      } catch (_) {
        if (rollbackFd == null) {
          await _attachQuietly(establishedFd, previous.attachedIds);
          _vpnState = (
            config: desired,
            fd: establishedFd,
            attachedIds: previous.attachedIds,
          );
          _dirty = true;
        } else {
          await _detachAllQuietly();
          await _stopVpnQuietly();
          _clearVpnState();
        }
      }
      rethrow;
    }
  }

  Future<void> _restoreAttachedVpn(
    int fd,
    AndroidVpnConfig config,
    List<String> ids, {
    required bool Function(int restoredCount) isDirty,
  }) async {
    final restored = await attachMobileTunFd(fd, ids);
    if (restored.instanceNames.isEmpty) {
      throw StateError('No mobile TUN member was restored');
    }
    _vpnState = (
      config: config,
      fd: fd,
      attachedIds: [...restored.instanceNames],
    );
    _dirty = isDirty(restored.instanceNames.length);
  }

  Future<int> _startVpn(AndroidVpnConfig config) => _vpn.start(
    networkName: _vpnLabel(config.networkNames),
    addresses: config.addresses,
    mtu: config.mtu,
    routes: config.routes,
    dns: config.dns,
    appProxyMode: config.appProxyMode.name,
    appProxyPackages: config.appProxyPackages,
  );

  Future<void> _detachAllQuietly() async {
    try {
      await attachMobileTunFd(0);
    } catch (_) {
      // Instances may already be gone.
    }
  }

  Future<void> _attachQuietly(int fd, List<String> ids) async {
    try {
      await attachMobileTunFd(fd, ids);
    } catch (_) {
      // Best-effort restoration.
    }
  }

  Future<void> _stopVpnQuietly() async {
    try {
      await _vpn.stop();
    } catch (_) {
      // The service is stopping anyway; nothing is left to report it to.
    }
  }
}

String _vpnLabel(List<String> names) => switch (names.length) {
  0 => 'Yukari',
  1 => names.single,
  _ => l10n.value.androidNotificationNetworks(names.length),
};
