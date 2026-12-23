part of 'qr_share_send_controller.dart';

/// Guest-mode draft state and mode switching.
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
}

String _generateGuestCredentialId() {
  final random = Random.secure();
  final suffix = List.generate(
    4,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  return 'guest-$suffix';
}
