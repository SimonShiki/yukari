part of 'network_instance_controller.dart';

/// Managed-credential public-key matching and hot-patch lease mutations.
extension NetworkInstanceCredentials on NetworkInstanceController {
  /// Wall-clock timestamp tracked for lease countdowns.
  DateTime get currentTime => _clockNow.value;

  /// Returns an independent copy of the credential with [credentialId], or null.
  ManagedCredential? credentialById(String credentialId) {
    final creds = network.value?.managedCredentials;
    if (creds == null) return null;
    for (final cred in creds) {
      if (cred.id == credentialId) return cred.copy();
    }
    return null;
  }

  /// Extends [credentialId]'s lease by [duration] from now or its current expiry,
  /// whichever is later, then persists and hot-patches if running.
  Future<bool> renewCredential(String credentialId, Duration duration) async {
    if (duration <= Duration.zero) return false;
    final now = _clock();
    final nowUnix = now.toUtc().millisecondsSinceEpoch ~/ 1000;
    final ok = await _mutateCredentials((creds) {
      final index = creds.indexWhere((c) => c.id == credentialId);
      if (index < 0) return false;
      final current = creds[index];
      final base = current.expiryUnix > nowUnix ? current.expiryUnix : nowUnix;
      creds[index] = current.copyWith(expiryUnix: base + duration.inSeconds);
      return true;
    });
    if (ok && !_disposed) _clockNow.value = now;
    return ok;
  }

  /// Validates and replaces the managed credential matching [updated.id],
  /// then persists and hot-patches if running.
  Future<bool> updateCredential(ManagedCredential updated) async {
    if (updated.id.trim().isEmpty ||
        updated.secret.trim().isEmpty ||
        updated.expiryUnix < 0) {
      return false;
    }
    final groups = _dedupeTrimmed(updated.groups);
    final cidrs = _dedupeTrimmed(updated.allowedProxyCidrs);
    for (final cidr in cidrs) {
      if (cidr.isEmpty ||
          (!isValidCidr(cidr, InternetAddressType.IPv4) &&
              !isValidCidr(cidr, InternetAddressType.IPv6))) {
        return false;
      }
    }
    final normalized = updated.copyWith(
      id: updated.id.trim(),
      secret: updated.secret.trim(),
      groups: groups,
      allowedProxyCidrs: cidrs,
    );
    return _mutateCredentials((creds) {
      final index = creds.indexWhere((c) => c.id == normalized.id);
      if (index < 0) return false;
      creds[index] = normalized;
      return true;
    });
  }

  /// Removes [credentialId] from the network, persisting and hot-patching.
  Future<bool> revokeCredential(String credentialId) =>
      _mutateCredentials((creds) {
        final before = creds.length;
        creds.removeWhere((c) => c.id == credentialId);
        return creds.length != before;
      });

  Future<bool> _mutateCredentials(
    bool Function(List<ManagedCredential> credentials) mutate,
  ) async {
    if (_disposed || _updatingCredentials.peek()) return false;
    final previous = saved.networks.peek()[id];
    if (previous == null) return false;

    final next = previous.copy();
    if (!mutate(next.managedCredentials)) return false;

    _updatingCredentials.value = true;
    try {
      return await persistAndHotPatchNetwork(
        id: id,
        previous: previous,
        next: next,
        backend: _backend,
        isRunning: () => isRunning.peek(),
        showMessage: showMessage,
        isDisposed: () => _disposed,
      );
    } finally {
      if (!_disposed) _updatingCredentials.value = false;
    }
  }

  void _syncCredentials(List<ManagedCredential> credentials) {
    final snapshot = [for (final c in credentials) c.toJson()];
    if (_lastCredentialsSnapshot != null &&
        deepEquals(_lastCredentialsSnapshot, snapshot)) {
      return;
    }
    _lastCredentialsSnapshot = snapshot;

    final activeSecrets = {for (final c in credentials) c.secret};
    _publicKeyCache.removeWhere((secret, _) => !activeSecrets.contains(secret));

    if (credentials.isEmpty) {
      _credentialDerivationGen++;
      if (_credentialsByPublicKey.peek().isNotEmpty) {
        _credentialsByPublicKey.value = const {};
      }
      return;
    }

    final copied = [for (final c in credentials) c.copy()];
    if (copied.every((c) => _publicKeyCache.containsKey(c.secret))) {
      _credentialsByPublicKey.value = _buildPublicKeyMap(copied);
      return;
    }

    final gen = ++_credentialDerivationGen;
    unawaited(_deriveCredentials(copied, gen));
  }

  Future<void> _deriveCredentials(
    List<ManagedCredential> credentials,
    int gen,
  ) async {
    for (final cred in credentials) {
      if (_publicKeyCache.containsKey(cred.secret)) continue;
      try {
        _publicKeyCache[cred.secret] = await derivePublicKey(cred.secret);
      } catch (_) {
        _publicKeyCache[cred.secret] = null;
      }
      if (_disposed || gen != _credentialDerivationGen) return;
    }
    _credentialsByPublicKey.value = _buildPublicKeyMap(credentials);
  }

  Map<String, ManagedCredential> _buildPublicKeyMap(
    List<ManagedCredential> credentials,
  ) {
    final map = <String, ManagedCredential>{};
    for (final cred in credentials) {
      final publicKey = _publicKeyCache[cred.secret];
      if (publicKey != null) map.putIfAbsent(publicKey, () => cred);
    }
    return Map.unmodifiable(map);
  }

  ManagedCredential? _matchCredential(
    Peer peer,
    Map<String, ManagedCredential> byPublicKey,
  ) {
    if (peer.identityType == IdentityType.sharedNode) return null;
    final key = peer.remotePublicKey;
    return key == null ? null : byPublicKey[key];
  }

  void _tickClockIfNeeded() {
    final creds = network.peek()?.managedCredentials;
    if (creds == null || creds.isEmpty) return;
    final next = _clock();
    final prev = _clockNow.peek();
    if (next.millisecondsSinceEpoch ~/ 60000 !=
        prev.millisecondsSinceEpoch ~/ 60000) {
      _clockNow.value = next;
    }
  }
}

List<String> _dedupeTrimmed(List<String> raw) {
  final seen = <String>{};
  final result = <String>[];
  for (final item in raw) {
    final trimmed = item.trim();
    if (trimmed.isNotEmpty && seen.add(trimmed)) result.add(trimmed);
  }
  return result;
}

bool _sameCredentialList(
  List<ManagedCredential> a,
  List<ManagedCredential> b,
) =>
    identical(a, b) ||
    (a.length == b.length &&
        a.indexed.every((e) => _sameCredential(e.$2, b[e.$1])));

bool _sameCredential(ManagedCredential a, ManagedCredential b) =>
    identical(a, b) ||
    (a.id == b.id &&
        a.secret == b.secret &&
        a.expiryUnix == b.expiryUnix &&
        a.allowRelay == b.allowRelay &&
        a.reusable == b.reusable &&
        listEquals(a.groups, b.groups) &&
        listEquals(a.allowedProxyCidrs, b.allowedProxyCidrs));
