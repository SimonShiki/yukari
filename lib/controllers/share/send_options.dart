part of 'qr_share_send_controller.dart';

/// Sender-side customizations for self-peer, peer filtering, and optional
/// network configs.
extension QrShareSendOptions on QrShareSendController {
  ShareOptions get _currentOptions => ShareOptions(
    selfPeerMode: selfPeerMode.value,
    selfHost: selfHost.value.trim().isEmpty ? null : selfHost.value.trim(),
    includeSelfPublicKey: includeSelfPublicKey.value,
    resolvedSelfPublicKey: _resolvedPublicKey,
    excludedPeerIndices: excludedPeerIndices.value,
    includeDns: includeDns.value,
    includeTransport: includeTransport.value,
    includeStun: includeStun.value,
  );

  bool _canBeEmptyFor(SelfPeerMode mode) =>
      extras.selfPeerNeedsHost &&
      (extras.selfPeerRequired || mode == SelfPeerMode.directOnly);

  void setSelfPeerMode(SelfPeerMode mode) {
    if (_disposed || exporting.value || !extras.selfPeer) return;
    if (extras.selfPeerRequired && mode == SelfPeerMode.off) return;
    if (selfPeerMode.value == mode) return;
    final next = _currentOptions.copyWith(selfPeerMode: mode);
    if (!_applyOptions(next, allowEmpty: _canBeEmptyFor(mode))) return;
    selfPeerMode.value = mode;
    if (mode != SelfPeerMode.off) {
      unawaited(_prepareSelfPeerResources());
    }
  }

  void setSelfHost(String host) {
    if (_disposed || exporting.value) return;
    if (selfHost.value == host) return;
    final trimmed = host.trim();
    final next = _currentOptions.copyWith(selfHost: trimmed);
    selfHost.value = host;
    _applyOptions(next, allowEmpty: _canBeEmptyFor(selfPeerMode.value));
  }

  void setIncludeSelfPublicKey(bool value) => _setFlag(
    available: extras.selfPublicKeyAvailable,
    signal: includeSelfPublicKey,
    value: value,
    next: _currentOptions.copyWith(includeSelfPublicKey: value),
  );

  void togglePeerIncluded(int index, bool included) {
    if (_disposed || exporting.value) return;
    final total = extras.selectablePeers.length;
    if (index < 0 || index >= total) return;
    final nextExcluded = Set<int>.from(excludedPeerIndices.value);
    if (included) {
      nextExcluded.remove(index);
    } else {
      final remaining = total - nextExcluded.length - 1;
      if (remaining <= 0 && selfPeerMode.value != SelfPeerMode.append) return;
      nextExcluded.add(index);
    }
    final next = _currentOptions.copyWith(excludedPeerIndices: nextExcluded);
    if (!_applyOptions(next)) return;
    excludedPeerIndices.value = Set.unmodifiable(nextExcluded);
  }

  void setIncludeDns(bool value) => _setFlag(
    available: extras.dnsConfigs,
    signal: includeDns,
    value: value,
    next: _currentOptions.copyWith(includeDns: value),
  );

  void setIncludeTransport(bool value) => _setFlag(
    available: extras.transportConfigs,
    signal: includeTransport,
    value: value,
    next: _currentOptions.copyWith(includeTransport: value),
  );

  void setIncludeStun(bool value) => _setFlag(
    available: extras.stunConfigs,
    signal: includeStun,
    value: value,
    next: _currentOptions.copyWith(includeStun: value),
  );

  void _setFlag({
    required bool available,
    required Signal<bool> signal,
    required bool value,
    required ShareOptions next,
  }) {
    if (_disposed || exporting.value || !available || signal.value == value) {
      return;
    }
    if (!_applyOptions(next, allowEmpty: _canBeEmptyFor(selfPeerMode.value))) {
      return;
    }
    signal.value = value;
  }

  /// Probes STUN for the device's public IPv4 address and adds it as a host
  /// suggestion chip without blocking the share page.
  Future<void> detectPublicAddress() async {
    if (_disposed || probingPublicHost.value) return;
    probingPublicHost.value = true;
    try {
      final candidate = await _probePublicHost();
      if (_disposed || candidate == null) return;
      final existing = hostCandidates.value;
      if (!existing.any((item) => item.host == candidate.host)) {
        hostCandidates.value = [...existing, candidate];
      }
    } finally {
      if (!_disposed) probingPublicHost.value = false;
    }
  }

  Future<void> _prepareSelfPeerResources() async {
    if (!_loadedLocalHosts) {
      _loadedLocalHosts = true;
      final local = await _loadLocalHosts();
      if (_disposed) return;
      if (local.isNotEmpty) {
        final seen = {for (final c in hostCandidates.value) c.host};
        hostCandidates.value = [
          ...hostCandidates.value,
          for (final c in local)
            if (seen.add(c.host)) c,
        ];
      }
    }
    if (!_resolvedKeyAttempted &&
        extras.selfPublicKeyAvailable &&
        resolvePublicKey != null) {
      _resolvedKeyAttempted = true;
      final key = await resolvePublicKey!();
      if (_disposed || key == null) return;
      _resolvedPublicKey = key;
      if (selfPeerMode.value != SelfPeerMode.off &&
          includeSelfPublicKey.value) {
        _applyOptions(
          _currentOptions,
          allowEmpty: _canBeEmptyFor(selfPeerMode.value),
        );
      }
    }
  }

  bool _applyOptions(ShareOptions options, {bool allowEmpty = false}) {
    final resolve = this.resolve;
    if (resolve == null) return false;
    final target = resolve(options);
    if (target.documents.isEmpty && !(allowEmpty && target.reason == null)) {
      return false;
    }
    if (target.documents.isNotEmpty &&
        documents.value.isNotEmpty &&
        listEquals(
          utf8.encode(encodeShareItems(target.documents)),
          _payload,
        )) {
      preview.value = target.extras.preview;
      return true;
    }
    documents.value = target.documents;
    preview.value = target.extras.preview;
    _restart();
    return true;
  }
}
