part of 'qr_share_send_controller.dart';

/// Sender-side customizations for self-peer, peer filtering, and optional
/// network configs.
extension QrShareSendOptions on QrShareSendController {
  ShareOptions get _currentOptions => ShareOptions(
    selfPeerMode: selfPeerMode.value,
    selfHost: selfHost.value.trim().isEmpty ? null : selfHost.value.trim(),
    includeSelfPublicKey: shareMode.value == ShareMode.guest
        ? true
        : includeSelfPublicKey.value,
    resolvedSelfPublicKey: _resolvedPublicKey,
    resolvedSelfPublicKeys: _resolvedPublicKeys,
    excludedPeerIndices: excludedPeerIndices.value,
    includeDns: includeDns.value,
    includeTransport: includeTransport.value,
    includeStun: includeStun.value,
    guestCredential: shareMode.value == ShareMode.guest
        ? _issuedGuestPayload
        : null,
  );

  bool _canBeEmptyFor(SelfPeerMode mode) =>
      extras.selfPeerNeedsHost &&
      (extras.selfPeerRequired || mode == SelfPeerMode.directOnly);

  void setSelfPeerMode(SelfPeerMode mode) {
    if (_disposed || exporting.value || !extras.selfPeer) return;
    if (extras.selfPeerRequired && mode == SelfPeerMode.off) return;
    if (selfPeerMode.value == mode) return;
    final clearAllExcluded =
        mode == SelfPeerMode.off &&
        extras.selectablePeers.isNotEmpty &&
        excludedPeerIndices.value.length >= extras.selectablePeers.length;
    final nextExcluded = clearAllExcluded
        ? const <int>{}
        : excludedPeerIndices.value;
    final next = _currentOptions.copyWith(
      selfPeerMode: mode,
      excludedPeerIndices: nextExcluded,
    );
    if (!_applyOptions(next, allowEmpty: _canBeEmptyFor(mode))) return;
    if (clearAllExcluded) excludedPeerIndices.value = const <int>{};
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

  void setIncludeSelfPublicKey(bool value) {
    if (shareMode.value == ShareMode.guest) return;
    _setFlag(
      available: selfPublicKeyAvailable.value,
      signal: includeSelfPublicKey,
      value: value,
      next: _currentOptions.copyWith(includeSelfPublicKey: value),
    );
  }

  void togglePeerIncluded(int index, bool included) {
    if (_disposed || exporting.value) return;
    final total = extras.selectablePeers.length;
    if (index < 0 || index >= total) return;
    final nextExcluded = Set<int>.from(excludedPeerIndices.value);
    if (included) {
      nextExcluded.remove(index);
    } else {
      final remaining = total - nextExcluded.length - 1;
      final canOfferSelfNow =
          selfPeerMode.value == SelfPeerMode.append &&
          (!extras.selfPeerNeedsHost ||
              (selfHost.value.trim().isNotEmpty && !selfHostInvalid.value));
      if (remaining <= 0 && !canOfferSelfNow) return;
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
    final tasks = <Future<void>>[];
    if (extras.selfPeerNeedsHost && !_loadedLocalHosts) {
      _loadedLocalHosts = true;
      tasks.add(_loadHostCandidatesSafely());
    }
    if (!_resolvedKeyAttempted &&
        selfPublicKeyAvailable.value &&
        (resolvePublicKey != null || resolvePublicKeys != null)) {
      _resolvedKeyAttempted = true;
      tasks.add(_loadPublicKeysSafely());
    }
    if (tasks.isNotEmpty) {
      await Future.wait(tasks);
    }
  }

  Future<void> _loadHostCandidatesSafely() async {
    try {
      final local = await _loadLocalHosts();
      if (_disposed || local.isEmpty) return;
      final seen = {for (final c in hostCandidates.value) c.host};
      hostCandidates.value = [
        ...hostCandidates.value,
        for (final c in local)
          if (seen.add(c.host)) c,
      ];
    } on Object {
      // Host suggestions are best-effort.
    }
  }

  Future<void> _loadPublicKeysSafely() async {
    try {
      String? singleKey;
      Map<String, String> multiKeys = const {};
      if (resolvePublicKeys != null) {
        multiKeys = await resolvePublicKeys!();
      } else if (resolvePublicKey != null) {
        singleKey = await resolvePublicKey!();
      }
      if (_disposed) return;
      if (singleKey == null && multiKeys.isEmpty) return;
      if (singleKey != null) _resolvedPublicKey = singleKey;
      if (multiKeys.isNotEmpty) _resolvedPublicKeys = Map.unmodifiable(multiKeys);
      if (selfPeerMode.value != SelfPeerMode.off &&
          includeSelfPublicKey.value &&
          !awaitingGuestIssue.value) {
        _applyOptions(
          _currentOptions,
          allowEmpty: _canBeEmptyFor(selfPeerMode.value),
        );
      }
    } on Object {
      // Derived public keys are optional when derivation fails.
    }
  }

  bool _applyOptions(ShareOptions options, {bool allowEmpty = false}) {
    final resolve = this.resolve;
    if (resolve == null) return false;
    final target = resolve(options);
    if (awaitingGuestIssue.value) {
      selfHostInvalid.value = target.extras.selfHostInvalid;
      documents.value = const [];
      preview.value = _guestDraftPreview();
      return true;
    }
    if (target.documents.isEmpty && !(allowEmpty && target.reason == null)) {
      selfHostInvalid.value = target.extras.selfHostInvalid;
      return false;
    }
    selfHostInvalid.value = target.extras.selfHostInvalid;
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
