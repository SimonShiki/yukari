part of 'qr_share_send_controller.dart';

/// Guest-mode draft state, secure-mode activation, and credential issuance.
extension QrShareSendGuest on QrShareSendController {
  SharedGuestCredential? get _issuedGuestPayload {
    final cred = issuedCredential.value;
    if (cred == null) return null;
    return SharedGuestCredential(
      id: cred.id,
      privateKey: cred.secret,
      expiryUnix: cred.expiryUnix,
    );
  }

  void _activateGuestSelfPeer() {
    includeSelfPublicKey.value = true;
    if (extras.selfPeer && selfPeerMode.peek() == SelfPeerMode.off) {
      selfPeerMode.value = extras.selfPeerRequired
          ? SelfPeerMode.directOnly
          : SelfPeerMode.append;
    }
  }

  ShareDocument? _guestDraftPreview() {
    final name = _guestPreviewName;
    if (name == null) return null;
    return ShareDocument(
      kind: ShareKind.network,
      name: name,
      peers: const [],
    );
  }

  void setShareMode(ShareMode mode) {
    if (_disposed ||
        exporting.value ||
        issuingGuest.value ||
        !extras.guestModeAvailable ||
        shareMode.value == mode) {
      return;
    }
    if (mode == ShareMode.guest) {
      _memberSelfPeerMode = selfPeerMode.value;
      _memberIncludePublicKey = includeSelfPublicKey.value;
      pause();
      shareMode.value = ShareMode.guest;
      _activateGuestSelfPeer();
      unawaited(_prepareSelfPeerResources());
      if (issuedCredential.value != null) {
        _applyOptions(
          _currentOptions,
          allowEmpty: _canBeEmptyFor(selfPeerMode.value),
        );
        if (!staticShare) play();
      } else {
        documents.value = const [];
        preview.value = _guestDraftPreview();
        _rebuild();
      }
      return;
    }
    pause();
    shareMode.value = ShareMode.member;
    selfPeerMode.value =
        _memberSelfPeerMode ??
        (extras.selfPeerRequired ? SelfPeerMode.directOnly : SelfPeerMode.off);
    includeSelfPublicKey.value = _memberIncludePublicKey ?? true;
    _applyOptions(
      _currentOptions,
      allowEmpty: _canBeEmptyFor(selfPeerMode.value),
    );
    if (!staticShare) play();
  }

  void setGuestCredentialId(String value) => guestCredentialId.value = value;

  void regenerateGuestCredentialId() =>
      guestCredentialId.value = _generateGuestCredentialId();

  void setGuestDuration(Duration duration) {
    if (duration > Duration.zero) guestDuration.value = duration;
  }

  void setGuestReusable(bool value) => guestReusable.value = value;

  void setGuestAllowRelay(bool value) => guestAllowRelay.value = value;

  void setGuestAllowedProxyCidrsText(String value) =>
      guestAllowedProxyCidrsText.value = value;

  void setGuestGroupsText(String value) => guestGroupsText.value = value;

  /// Validates [value] as a new unique guest credential ID.
  String? validateGuestCredentialId(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return l10n.value.shareGuestCredentialIdEmpty;
    if (trimmed.length > shareMaxCredentialIdLength) {
      return l10n.value.shareGuestCredentialIdTooLong;
    }
    final netId = networkId;
    if (netId != null) {
      final creds = saved.networks.peek()[netId]?.managedCredentials ?? const [];
      if (creds.any((c) => c.id == trimmed)) {
        return l10n.value.shareGuestCredentialIdDuplicate;
      }
    }
    return null;
  }

  /// Enables secure mode on the target network, generating an X25519 key pair.
  Future<bool> enableSecureMode() async {
    final netId = networkId;
    if (_disposed || enablingSecureMode.peek() || netId == null) return false;
    final previous = saved.networks.peek()[netId];
    if (previous == null) return false;

    enablingSecureMode.value = true;
    try {
      final next = previous.copy();
      final mode = next.secureMode ??= SecureMode();
      mode.enabled = true;
      final existingKey = mode.localPrivateKey;
      final privateKey =
          existingKey != null &&
              existingKey.isNotEmpty &&
              isValidPrivateKey(existingKey)
          ? existingKey
          : generatePrivateKey();
      final publicKey = await derivePublicKey(privateKey);
      mode
        ..localPrivateKey = privateKey
        ..localPublicKey = publicKey;

      try {
        await saved.updateNetwork(netId, next.copy());
      } catch (error) {
        if (!_disposed) showMessage?.call(l10n.value.controllerSave('$error'));
        return false;
      }
      if (_disposed) return false;
      _resolvedPublicKey = publicKey;
      _resolvedPublicKeys = Map.unmodifiable({netId: publicKey});
      secureModeEnabled.value = true;
      _activateGuestSelfPeer();
      if (running.instances.peek()[netId] != null) {
        showMessage?.call(l10n.value.shareGuestSecureModeRestartHint);
      }
      unawaited(_prepareSelfPeerResources());
      return true;
    } finally {
      if (!_disposed) enablingSecureMode.value = false;
    }
  }

  /// Issues a fresh guest credential, persists + hot-patches it, and starts
  /// the guest QR stream (never leaking `networkSecret`).
  Future<bool> issueGuestCredential() async {
    final netId = networkId;
    if (_disposed ||
        issuingGuest.peek() ||
        shareMode.peek() != ShareMode.guest ||
        !secureModeEnabled.peek() ||
        issuedCredential.peek() != null ||
        netId == null) {
      return false;
    }
    final previous = saved.networks.peek()[netId];
    if (previous == null) return false;
    final id = guestCredentialId.peek().trim();
    if (id.isEmpty ||
        id.length > shareMaxCredentialIdLength ||
        previous.managedCredentials.any((c) => c.id == id)) {
      return false;
    }
    final duration = guestDuration.peek();
    if (duration <= Duration.zero) return false;

    final cidrs = _dedupeLines(splitLines(guestAllowedProxyCidrsText.peek()));
    for (final cidr in cidrs) {
      if (!isValidCidr(cidr, InternetAddressType.IPv4) &&
          !isValidCidr(cidr, InternetAddressType.IPv6)) {
        return false;
      }
    }
    final groups = _dedupeLines(splitLines(guestGroupsText.peek()));

    issuingGuest.value = true;
    try {
      await _ensureLocalPublicKey(netId);
      if (_disposed) return false;

      final secret = generatePrivateKey();
      final expiryUnix =
          (_clock().toUtc().millisecondsSinceEpoch ~/ 1000) +
          duration.inSeconds;
      final credential = ManagedCredential(
        id: id,
        secret: secret,
        expiryUnix: expiryUnix,
        groups: groups,
        allowRelay: guestAllowRelay.peek(),
        allowedProxyCidrs: cidrs,
        reusable: guestReusable.peek(),
      );
      final guestPayload = SharedGuestCredential(
        id: credential.id,
        privateKey: credential.secret,
        expiryUnix: credential.expiryUnix,
      );

      // Dry-run resolve before touching saved state so missing/invalid host
      // never pollutes managedCredentials.
      final dryRun = resolve?.call(
        _currentOptions.copyWith(
          includeSelfPublicKey: true,
          guestCredential: guestPayload,
        ),
      );
      if (dryRun == null ||
          dryRun.documents.isEmpty ||
          dryRun.reason != null) {
        selfHostInvalid.value =
            dryRun?.extras.selfHostInvalid ?? selfHostInvalid.peek();
        return false;
      }

      final next = previous.copy()..managedCredentials.add(credential.copy());
      try {
        await saved.updateNetwork(netId, next.copy());
      } catch (error) {
        if (!_disposed) showMessage?.call(l10n.value.controllerSave('$error'));
        return false;
      }

      if (running.instances.peek()[netId] != null) {
        try {
          await _backend.patchConfig(netId, previous, next);
        } catch (error) {
          try {
            await saved.updateNetwork(netId, previous.copy());
          } catch (_) {}
          if (!_disposed) {
            showMessage?.call(
              l10n.value.controllerNetworkPatch(next.networkName, '$error'),
            );
          }
          return false;
        }
        try {
          await running.refreshInstances(_backend);
        } catch (_) {}
      }
      if (_disposed) return false;

      issuedCredential.value = credential;
      final target = resolve!(
        _currentOptions.copyWith(
          includeSelfPublicKey: true,
          guestCredential: guestPayload,
        ),
      );
      documents.value = target.documents;
      preview.value = target.extras.preview;
      selfHostInvalid.value = target.extras.selfHostInvalid;
      _restart();
      if (!staticShare) play();
      return true;
    } finally {
      if (!_disposed) issuingGuest.value = false;
    }
  }

  Future<void> _ensureLocalPublicKey(String netId) async {
    if (_resolvedPublicKey != null || _resolvedPublicKeys[netId] != null) {
      return;
    }
    try {
      if (resolvePublicKeys != null) {
        final multi = await resolvePublicKeys!();
        if (multi.isNotEmpty) _resolvedPublicKeys = Map.unmodifiable(multi);
      } else if (resolvePublicKey != null) {
        _resolvedPublicKey = await resolvePublicKey!();
      }
    } on Object {
      // Best-effort; fall back to whatever is already on the saved network.
    }
  }
}

String _generateGuestCredentialId() {
  final random = Random.secure();
  final suffix = List.generate(
    4,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  return 'guest-$suffix';
}

List<String> _dedupeLines(List<String> raw) {
  final seen = <String>{};
  return [
    for (final item in raw)
      if (item.isNotEmpty && seen.add(item)) item,
  ];
}
