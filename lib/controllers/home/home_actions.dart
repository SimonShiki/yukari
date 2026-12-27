part of 'home_controller.dart';

/// The actions the home page invokes, and the controller's lifecycle.
extension HomeActions on HomeController {
  /// Refreshes while visible in the foreground, probing NAT on first use.
  /// Resuming starts a new traffic sample rather than averaging a hidden gap.
  void setActive(bool active) {
    if (_disposed || _active == active) return;
    _active = active;
    _effect?.call();
    _effect = null;
    _timerEffect?.call();
    _timerEffect = null;
    _timer?.cancel();
    _timer = null;
    _traffic = null;
    if (!active) return;
    _effect = effect(() {
      networks.value;
      status.value;
      backendKind.value;
      untracked(() {
        refresh();
        checkServiceVersion();
      });
    });
    _timerEffect = effect(() {
      final shouldTick = _active && runningCount.value > 0;
      untracked(() => _syncTrafficTimer(shouldTick));
    });
    if (!_started) {
      _started = true;
      unawaited(detectNat());
    }
  }

  /// Samples traffic counters only while visible and at least one instance runs.
  void _syncTrafficTimer(bool shouldTick) {
    if (!shouldTick) {
      _timer?.cancel();
      _timer = null;
      _traffic = null;
      return;
    }
    _timer ??= Timer.periodic(refreshInterval, (_) => refresh());
  }

  /// Re-collects the running instances into the shared store, falling back to
  /// the last known state when the backend cannot answer.
  Future<void> refresh() {
    if (_refreshFuture != null || _disposed) return Future<void>.value();
    final future = _runRefresh();
    _refreshFuture = future;
    return future;
  }

  Future<void> _runRefresh() async {
    try {
      Map<String, Instance>? collected;
      try {
        collected = await running.refreshInstances(_activeBackend.value);
      } catch (_) {
        // The backend's own status signal tells the user it is unreachable.
      }
      if (_disposed) return;
      // A failed collection measured nothing, so the last sample stands.
      final fresh = collected;
      if (fresh != null) {
        batch(() {
          _measure(fresh);
          final current = _probeResult.value;
          if (current == null || current.natType == NatType.unknown) {
            if (_cachedStunInfo() case final cached?) {
              _probeResult.value = cached;
            }
          }
        });
      }
    } finally {
      // Whatever happened, the next refresh must not be swallowed: release
      // the guard first, then tell the page the dashboard has data. A
      // disposed signal cannot be written, so a disposed controller only
      // resets the guard and stops refreshing anyway.
      _refreshFuture = null;
      if (!_disposed) refreshed.value = true;
    }
  }

  /// Detects the NAT type through EasyTier's STUN detector, reusing a running
  /// instance's non-unknown `stun_info` as an instant cache hit unless [force]
  /// is true.
  Future<void> detectNat({bool force = false}) async {
    if (probing.value || _disposed) return;
    probing.value = true;
    try {
      if (!force) {
        if (_refreshFuture case final pending?) {
          await pending;
          if (_disposed) return;
        }
        if (_cachedStunInfo() case final cached?) {
          _probeResult.value = cached;
          return;
        }
      }
      final probe = await (_probe != null
          ? _probe()
          : _activeBackend.value.probeNat());
      if (_disposed) return;
      _probeResult.value = probe;
    } catch (_) {
      if (_disposed) return;
      _probeResult.value = const NatProbe();
    } finally {
      if (!_disposed) probing.value = false;
    }
  }

  /// Reads the version of the background service, when one answers.
  Future<void> checkServiceVersion() async {
    int? version;
    try {
      version = await _probeServiceVersion();
    } catch (_) {
      version = null;
    }
    if (!_disposed) serviceVersion.value = version;
  }

  /// Marks that Settings should focus the background service section.
  void requestServiceUpgrade() => active.focusServiceSection.value = true;

  /// Hides the banner for [version] during this session.
  void dismissUpdate(String version) =>
      updates.dismissUpdateForSession(version);

  /// Opens [url] only when it points to HTTPS on the official website.
  Future<bool> openUpdateUrl(Uri url) =>
      launchAllowedUpdateUri(url, _launchUrl);

  /// Releases the effect, the timer and every signal this controller created.
  void dispose() {
    if (_disposed) return;
    setActive(false);
    _disposed = true;
    disposeSignals();
    _traffic = null;
  }
}
