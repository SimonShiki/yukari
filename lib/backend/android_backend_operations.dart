part of 'android_backend.dart';

extension _AndroidBackendOperations on AndroidBackend {
  Future<T> _runVpnOp<T>(Future<T> Function() action) {
    final next = _vpnQueue.then((_) => action(), onError: (_) => action());
    _vpnQueue = next.then<void>((_) {}, onError: (_) {});
    return next;
  }

  List<String> _orderedMemberIds([String? candidateId]) {
    final ordered = <String>[];
    final seen = <String>{};
    for (final name in _attachedNames) {
      if (_tunMembers.containsKey(name) && seen.add(name)) {
        ordered.add(name);
      }
    }
    for (final name in _tunMembers.keys) {
      if (seen.add(name)) {
        ordered.add(name);
      }
    }
    if (candidateId != null && seen.add(candidateId)) {
      ordered.add(candidateId);
    }
    return ordered;
  }

  bool _attachedConfigDiffers(
    MobileTunConfig actual,
    AndroidVpnConfig established,
    Map<String, Network> members,
  ) =>
      buildAndroidVpnConfig(actual, members, appProxy: _appProxy()) !=
      established;

  Future<void> _reconcileVpn() async {
    if (_tunMembers.isEmpty) return;

    final MobileTunConfig tunConfig;
    try {
      tunConfig = await getMobileTunConfig(_orderedMemberIds());
    } catch (_) {
      return;
    }

    if (tunConfig.addresses.isEmpty) {
      if (_activeVpnConfig != null) {
        try {
          await _detachAllQuietly();
          await _vpn.stop();
          _clearVpnState();
        } catch (_) {
          // Retry on next collection.
        }
      }
      return;
    }

    final nextConfig = buildAndroidVpnConfig(
      tunConfig,
      _tunMembers,
      appProxy: _appProxy(),
    );
    if (nextConfig == _activeVpnConfig && !_needsVpnRebuild) return;

    try {
      await _rebuildVpn(nextConfig, targetIds: tunConfig.instanceNames);
    } catch (_) {
      // Keep the surviving interface attached and retry on a later poll.
    }
  }

  void _clearVpnState() {
    _activeVpnConfig = null;
    _activeFd = null;
    _attachedNames = [];
    _needsVpnRebuild = false;
  }

  Future<void> _rebuildVpn(
    AndroidVpnConfig config, {
    required List<String> targetIds,
    int? activeFd,
    AndroidVpnConfig? activeConfig,
  }) async {
    final previousFd = activeFd ?? _activeFd;
    final previousConfig = activeConfig ?? _activeVpnConfig;
    final previousIds = _attachedNames.isNotEmpty
        ? [..._attachedNames]
        : _tunMembers.keys.toList();

    if (_activeFd != null) {
      await _detachAllQuietly();
    }

    int? establishedFd;
    try {
      final fd = establishedFd = await _startVpn(config);
      final actual = await attachMobileTunFd(fd, targetIds);
      if (actual.instanceNames.isEmpty) {
        throw StateError('No mobile TUN member was attached');
      }
      _activeVpnConfig = config;
      _activeFd = fd;
      _attachedNames = [...actual.instanceNames];
      _needsVpnRebuild = _attachedConfigDiffers(actual, config, _tunMembers);
    } catch (_) {
      _needsVpnRebuild = true;
      if (establishedFd == null) {
        if (previousFd != null) {
          await _attachQuietly(previousFd, previousIds);
        }
        _activeVpnConfig = previousConfig;
        _activeFd = previousFd;
        _attachedNames = previousIds;
        rethrow;
      }

      await _detachAllQuietly();
      if (previousConfig == null) {
        await _stopVpnQuietly();
        _activeVpnConfig = null;
        _activeFd = null;
        _attachedNames = [];
        rethrow;
      }
      if (previousConfig == config) {
        _activeVpnConfig = config;
        _activeFd = establishedFd;
        _attachedNames = [];
        rethrow;
      }

      int? rollbackFd;
      try {
        rollbackFd = await _startVpn(previousConfig);
        final rolledBack = await attachMobileTunFd(rollbackFd, previousIds);
        if (rolledBack.instanceNames.isEmpty) {
          throw StateError('No mobile TUN member was restored');
        }
        _activeVpnConfig = previousConfig;
        _activeFd = rollbackFd;
        _attachedNames = [...rolledBack.instanceNames];
        _needsVpnRebuild = false;
      } catch (_) {
        if (rollbackFd == null) {
          await _attachQuietly(establishedFd, previousIds);
          _activeVpnConfig = config;
          _activeFd = establishedFd;
          _attachedNames = previousIds;
        } else {
          await _detachAllQuietly();
          await _stopVpnQuietly();
          _activeVpnConfig = null;
          _activeFd = null;
          _attachedNames = [];
        }
      }
      rethrow;
    }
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
  _ => '${names.first} (+${names.length - 1})',
};
