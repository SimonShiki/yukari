import 'dart:async';

import 'package:signals/signals.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/models.dart';

import '../../signals/backend.dart' as backends;
import '../../signals/instances.dart' as running;
import '../../signals/networks.dart' as saved;
import '../signal_scope.dart';

/// Polls runtime ACL hit statistics and connection tracking for one instance.
class AclStatsController with SignalScope {
  AclStatsController({
    required this.id,
    NetworkBackend? backend,
    this.refreshInterval = const Duration(seconds: 2),
    ReadonlySignal<Map<String, Instance>>? runningInstances,
  }) : _injected = backend,
       _runningInstances = runningInstances ?? running.instances {
    var wasRunning = isRunning.peek();
    addCleanup(
      effect(() {
        final nowRunning = isRunning.value;
        if (!nowRunning) {
          stats.value = null;
          errorMessage.value = null;
        } else if (!wasRunning && _active) {
          unawaited(refresh());
        }
        wasRunning = nowRunning;
      }),
    );
  }

  /// Key of the network in the saved network collection.
  final String id;
  final Duration refreshInterval;
  final NetworkBackend? _injected;
  final ReadonlySignal<Map<String, Instance>> _runningInstances;

  late final ReadonlySignal<Network?> network = derive(
    () => saved.networks.value[id],
  );
  late final ReadonlySignal<String> networkName = derive(
    () => network.value?.networkName ?? '',
  );
  late final ReadonlySignal<bool> isRunning = derive(
    () => _runningInstances.value.containsKey(id),
  );

  late final Signal<AclStats?> stats = own(null);
  late final Signal<bool> loading = own(false);
  late final Signal<bool> refreshing = own(false);
  late final Signal<String?> errorMessage = own(null);
  late final Signal<bool> connTrackExpanded = own(false);

  late final ReadonlySignal<List<AclRuleStat>> ruleStats = derive(
    () => stats.value?.rules ?? const <AclRuleStat>[],
  );
  late final ReadonlySignal<List<AclConnTrackEntry>> connTrack = derive(
    () => stats.value?.connTrack ?? const <AclConnTrackEntry>[],
  );
  late final ReadonlySignal<int> totalRuleHits = derive(
    () => ruleStats.value.fold<int>(0, (sum, entry) => sum + entry.packetCount),
  );
  late final ReadonlySignal<int> totalRuleBytes = derive(
    () => ruleStats.value.fold<int>(0, (sum, entry) => sum + entry.byteCount),
  );
  late final ReadonlySignal<int> connTrackCount = derive(
    () => connTrack.value.length,
  );

  Timer? _timer;
  bool _active = false;
  bool _fetching = false;
  bool _loadedOnce = false;
  bool _disposed = false;

  NetworkBackend get _backend => _injected ?? backends.backend.value;

  /// Runs periodic polling only while the owning page is in the foreground.
  void setActive(bool active) {
    if (active == _active || _disposed) return;
    _active = active;
    _timer?.cancel();
    _timer = null;
    if (!active) return;
    unawaited(refresh());
    _timer = Timer.periodic(refreshInterval, (_) => unawaited(refresh()));
  }

  /// Fetches the latest runtime ACL statistics from the active backend.
  Future<void> refresh({bool manual = false}) async {
    if (_disposed || _fetching) return;
    if (!isRunning.peek()) {
      stats.value = null;
      errorMessage.value = null;
      return;
    }
    _fetching = true;
    if (!_loadedOnce) {
      loading.value = true;
    } else if (manual) {
      refreshing.value = true;
    }
    try {
      final result = await _backend.getAclStats(id);
      if (_disposed) return;
      if (!isRunning.peek()) {
        stats.value = null;
        errorMessage.value = null;
        return;
      }
      stats.value = result;
      errorMessage.value = null;
      _loadedOnce = true;
    } catch (error) {
      if (_disposed) return;
      errorMessage.value = '$error';
    } finally {
      _fetching = false;
      if (!_disposed) {
        loading.value = false;
        refreshing.value = false;
      }
    }
  }

  /// Expands or collapses the active connection tracking section.
  void toggleConnTrack() =>
      connTrackExpanded.value = !connTrackExpanded.peek();

  void dispose() {
    _disposed = true;
    _active = false;
    _timer?.cancel();
    _timer = null;
    disposeSignals();
  }
}
