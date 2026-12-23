part of 'network_page_controller.dart';

/// The list's refresh cycle, its foreground timer and the row data it derives.
extension NetworkPageRefresh on NetworkPageController {
  /// Starts the effect that keeps the selection pointing at a saved network.
  void start() {
    addCleanup(
      effect(() {
        final networks = saved.networks.value;
        final selected = selectedId.peek();
        if (networks.isEmpty) {
          if (selected != null) selectedId.value = null;
          if (editingRunningId.peek() != null) editingRunningId.value = null;
        } else if (selected == null || !networks.containsKey(selected)) {
          final next = networks.keys.first;
          selectedId.value = next;
          if (editingRunningId.peek() != next) editingRunningId.value = null;
        }
      }),
    );
  }

  /// Refreshes while the list is visible in the foreground, and keeps the
  /// periodic refresh running for exactly as long as something runs.
  void setActive(bool active) {
    if (active == _active || _disposed) return;
    _active = active;
    if (!active) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    unawaited(refresh());
  }

  /// Collects every running instance into the shared store, and records the
  /// events it reports.
  Future<void> refresh() async {
    if (_disposed || refreshing.peek()) return;
    refreshing.value = true;
    try {
      final collected = await running.refreshInstances(activeBackend);
      if (_disposed) return;
      batch(() {
        refreshError.value = null;
        _dropResolved(collected);
      });
    } catch (error) {
      // The backend's own status tells the user it is unreachable; the last
      // known state stays on screen.
      if (!_disposed) {
        refreshError.value = l10n.value.controllerRefresh('$error');
      }
    } finally {
      // A disposed controller must not touch its signals or start a timer.
      if (!_disposed) {
        refreshing.value = false;
        _syncTimer();
      }
    }
  }

  /// The periodic refresh only exists while the list is active and something
  /// runs, or the last refresh failed and must be retried; an idle page that
  /// reached its backend leaves no timer behind.
  void _syncTimer() {
    final ticking =
        _active && (instances.peek().isNotEmpty || refreshError.peek() != null);
    if (!ticking) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(refreshInterval, (_) => unawaited(refresh()));
  }

  /// Drops the markers of start/stop requests that the backend settled.
  void _dropResolved(Map<String, Instance> collected) {
    final resolved = {
      for (final MapEntry(:key, :value) in transitions.peek().entries)
        if (switch (value) {
          NetworkTransition.starting => collected.containsKey(key),
          NetworkTransition.stopping => !collected.containsKey(key),
          // A failed start clears once the instance is actually up.
          NetworkTransition.failed => collected.containsKey(key),
        })
          key,
    };
    if (resolved.isEmpty) return;
    transitions.value = {
      for (final MapEntry(:key, :value) in transitions.peek().entries)
        if (!resolved.contains(key)) key: value,
    };
  }

  NetworkCardData _card(String id, Network network, {required bool settled}) {
    final transition = transitions.value[id];
    final summary = _instanceSummaries.value[id];
    final running = summary != null;
    final busy = isBusy(id);
    final status = switch (transition) {
      NetworkTransition.starting => InstanceStatus.starting,
      NetworkTransition.stopping => InstanceStatus.stopping,
      NetworkTransition.failed => InstanceStatus.failed,
      null =>
        settled
            ? summary?.status ?? InstanceStatus.stopped
            : InstanceStatus.unknown,
    };
    return NetworkCardData(
      id: id,
      name: network.networkName,
      status: status,
      running: running,
      busy: busy,
      errorMessage: summary?.errorMessage,
      onEdit: () => unawaited(edit(id)),
      onShare: () => shareByQr(id),
      onExport: () => unawaited(exportConfig(id)),
      onLog: () => unawaited(log(id)),
      onDelete: () => delete(id),
      onToggle: busy || !settled ? null : (start) => toggle(id, start),
    );
  }
}

typedef _InstanceSummary = ({InstanceStatus status, String? errorMessage});

Map<String, _InstanceSummary> _summarizeInstances(
  Map<String, Instance> instances,
) => {
  for (final MapEntry(:key, :value) in instances.entries)
    key: (status: value.status, errorMessage: value.errorMessage),
};

bool _sameInstanceSummaries(
  Map<String, _InstanceSummary> a,
  Map<String, _InstanceSummary> b,
) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  final keysA = a.keys.iterator;
  for (final MapEntry(:key, :value) in b.entries) {
    if (!keysA.moveNext() || keysA.current != key || a[key] != value) {
      return false;
    }
  }
  return true;
}
