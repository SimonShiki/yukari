import 'dart:async';

import 'package:signals/signals.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/models.dart';

import '../../signals/backend.dart' as backends;
import '../../signals/instances.dart' as running;
import '../../signals/networks.dart' as saved;
import '../../utils/acl_stats_equality.dart';
import '../../utils/acl_stats_matcher.dart';
import '../signal_scope.dart';

/// Top-level visual state of [AclStatsPage] so periodic polls never rebuild
/// the outer page scaffold while [ready].
enum AclStatsViewState { notRunning, loading, error, unavailable, ready }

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
          _generation++;
          _fetching = false;
          _loadedOnce = false;
          batch(() {
            stats.value = null;
            errorMessage.value = null;
            loading.value = false;
            refreshing.value = false;
          });
        } else if (!wasRunning && _active) {
          unawaited(refresh());
        }
        wasRunning = nowRunning;
      }),
    );
    // Keep the derived page signals current. A lazily-evaluated computed that
    // recomputes inside a widget build leaks its inner sources (such as
    // `stats`) into that builder's subscriptions, so the first poll would
    // rebuild every metric even when its own value is unchanged.
    addCleanup(
      effect(() {
        viewState.value;
        totalRuleHits.value;
        totalRuleBytes.value;
        connTrackCount.value;
        hasAnyRuleStats.value;
        unmatchedRules.value;
        connTrack.value;
        matchedStats.value;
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
  late final ReadonlySignal<AclConfig?> acl = derive(() => network.value?.acl);
  late final ReadonlySignal<List<AclChain>> chains = derive(
    () => acl.value?.chains ?? const <AclChain>[],
  );
  late final ReadonlySignal<bool> hasConfiguredChains = derive(
    () => chains.value.isNotEmpty,
  );
  late final ReadonlySignal<bool> isRunning = derive(
    () => _runningInstances.value.containsKey(id),
  );

  late final Signal<AclStats?> stats = own(null);
  late final Signal<bool> loading = own(false);
  late final Signal<bool> refreshing = own(false);
  late final Signal<String?> errorMessage = own(null);
  late final Signal<bool> connTrackExpanded = own(false);

  late final ReadonlySignal<List<AclRuleStat>> ruleStats = derive(() {
    final next = stats.value?.rules ?? const <AclRuleStat>[];
    if (sameAclRuleStats(_lastRuleStats, next)) return _lastRuleStats;
    return _lastRuleStats = next;
  });
  late final ReadonlySignal<AclStatsMatch> matchedStats = derive(
    () => matchAclRuleStats(chains.value, ruleStats.value),
  );
  late final ReadonlySignal<List<AclRuleStat>> unmatchedRules = derive(() {
    final next = matchedStats.value.unmatched;
    if (sameAclRuleStats(_lastUnmatchedRules, next)) return _lastUnmatchedRules;
    return _lastUnmatchedRules = next;
  });
  late final ReadonlySignal<bool> hasAnyRuleStats = derive(
    () => hasConfiguredChains.value || unmatchedRules.value.isNotEmpty,
  );
  late final ReadonlySignal<List<AclConnTrackEntry>> connTrack = derive(() {
    final next = stats.value?.connTrack ?? const <AclConnTrackEntry>[];
    if (sameAclConnTrackEntries(_lastConnTrack, next)) return _lastConnTrack;
    return _lastConnTrack = next;
  });
  late final ReadonlySignal<int> totalRuleHits = derive(
    () => ruleStats.value.fold<int>(0, (sum, entry) => sum + entry.packetCount),
  );
  late final ReadonlySignal<int> totalRuleBytes = derive(
    () => ruleStats.value.fold<int>(0, (sum, entry) => sum + entry.byteCount),
  );
  late final ReadonlySignal<int> connTrackCount = derive(
    () => connTrack.value.length,
  );
  late final ReadonlySignal<AclStatsViewState> viewState = derive(() {
    if (!isRunning.value) return AclStatsViewState.notRunning;
    if (stats.value != null) return AclStatsViewState.ready;
    if (loading.value) return AclStatsViewState.loading;
    if (errorMessage.value != null) return AclStatsViewState.error;
    return AclStatsViewState.unavailable;
  });

  /// Primitive hit counter projection for one rule slot so only that rule's
  /// badge rebuilds when its counters change.
  ReadonlySignal<AclRuleHitCount?> hitCountAt(int chainIndex, int ruleIndex) =>
      _slotHits.putIfAbsent(
        (chainIndex, ruleIndex),
        () => derive(() {
          final stat = matchedStats.value.statAt(chainIndex, ruleIndex);
          return stat == null
              ? null
              : (packetCount: stat.packetCount, byteCount: stat.byteCount);
        })..peek(),
      );

  final _slotHits = <(int, int), Computed<AclRuleHitCount?>>{};
  List<AclRuleStat> _lastRuleStats = const [];
  List<AclRuleStat> _lastUnmatchedRules = const [];
  List<AclConnTrackEntry> _lastConnTrack = const [];

  Timer? _timer;
  bool _active = false;
  bool _fetching = false;
  bool _loadedOnce = false;
  bool _disposed = false;
  int _generation = 0;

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
      batch(() {
        stats.value = null;
        errorMessage.value = null;
        loading.value = false;
        refreshing.value = false;
      });
      return;
    }
    _fetching = true;
    final gen = _generation;
    if (!_loadedOnce) {
      loading.value = true;
    } else if (manual) {
      refreshing.value = true;
    }
    try {
      final result = await _backend.getAclStats(id);
      if (_disposed || gen != _generation) return;
      if (!isRunning.peek()) {
        batch(() {
          stats.value = null;
          errorMessage.value = null;
          loading.value = false;
          refreshing.value = false;
        });
        return;
      }
      final unchanged = sameAclStats(stats.peek(), result);
      _loadedOnce = true;
      batch(() {
        if (!unchanged) stats.value = result;
        errorMessage.value = null;
        loading.value = false;
        refreshing.value = false;
      });
    } catch (error) {
      if (_disposed || gen != _generation) return;
      batch(() {
        errorMessage.value = '$error';
        loading.value = false;
        refreshing.value = false;
      });
    } finally {
      if (gen == _generation) {
        _fetching = false;
        if (!_disposed) {
          batch(() {
            loading.value = false;
            refreshing.value = false;
          });
        }
      }
    }
  }

  /// Expands or collapses the active connection tracking section.
  void toggleConnTrack() =>
      connTrackExpanded.value = !connTrackExpanded.peek();

  void dispose() {
    _disposed = true;
    _active = false;
    _generation++;
    _timer?.cancel();
    _timer = null;
    _slotHits.clear();
    _lastRuleStats = const [];
    _lastUnmatchedRules = const [];
    _lastConnTrack = const [];
    disposeSignals();
  }
}
