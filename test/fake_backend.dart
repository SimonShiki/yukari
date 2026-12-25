import 'dart:async';
import 'dart:math' as math;

import 'package:signals/signals.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/utils/network_config_patch.dart';

/// A backend that pretends to run instances, recording what it was asked.
class FakeBackend extends NetworkBackend {
  FakeBackend({this.collected});

  /// EasyTier information by network id; defaults to the started ones.
  final Map<String, Map<String, Object?>> Function()? collected;
  final started = <String, Network>{};
  final patched =
      <
        ({
          String id,
          Network previous,
          Network next,
          Map<String, Object?>? patch,
        })
      >[];
  final stopped = <String>[];
  final aclStats = <String, AclStats>{};
  final logLevels = <RuntimeLogLevel>[];
  final _changes = StreamController<void>.broadcast();
  final _events = <String, List<InstanceEvent>>{};
  final _latestSeq = <String, int>{};
  final _runtimeLogs = <RuntimeLogEntry>[];
  int _latestLogSeq = 0;
  Object? startError;
  Object? patchError;
  Object? recoverError;
  Object? setLogLevelError;
  int recoverCalls = 0;
  TunAccess access = TunAccess.granted;

  @override
  BackendKind get kind => BackendKind.ffi;

  @override
  final ReadonlySignal<BackendStatus> status = signal(BackendStatus.ready);

  @override
  Stream<void> get instanceChanges => _changes.stream;

  /// Emits a change notification on [instanceChanges].
  void notifyChange() {
    if (!_changes.isClosed && _changes.hasListener) {
      _changes.add(null);
    }
  }

  /// Appends a monotonic [InstanceEvent] to [id]'s buffer.
  InstanceEvent pushEvent(
    String id,
    Object? event, {
    int? timestampMs,
    bool notify = false,
  }) {
    final nextSeq = (_latestSeq[id] ?? 0) + 1;
    _latestSeq[id] = nextSeq;
    final entry = InstanceEvent(
      seq: nextSeq,
      timestampMs:
          timestampMs ?? DateTime.utc(2024, 1, 1).millisecondsSinceEpoch,
      event: event,
    );
    _events.putIfAbsent(id, () => []).add(entry);
    if (notify) notifyChange();
    return entry;
  }

  /// Replaces or drops [id]'s simulated ring buffer (e.g., to simulate restart).
  void resetEvents(String id, {int latestSeq = 0}) {
    _events.remove(id);
    if (latestSeq == 0) {
      _latestSeq.remove(id);
    } else {
      _latestSeq[id] = latestSeq;
    }
  }

  Map<String, Map<String, Object?>> _snapshot() =>
      collected?.call() ??
      {
        for (final id in started.keys) id: {'running': true},
      };

  @override
  Future<Map<String, Map<String, Object?>>> collectInfos() async => _snapshot();

  @override
  Future<Map<String, Object?>?> collectInstanceInfo(String id) async =>
      _snapshot()[id];

  @override
  Future<InstanceEventBatch?> drainInstanceEvents(
    String id, {
    int afterSeq = 0,
    int limit = 200,
  }) async {
    final buffer = _events[id];
    final latestSeq = _latestSeq[id];
    if (buffer == null && latestSeq == null) return null;
    final entries = buffer ?? const <InstanceEvent>[];
    final seq = latestSeq ?? 0;
    final dropped = entries.isNotEmpty && entries.first.seq > afterSeq + 1;
    final filtered = limit <= 0
        ? const <InstanceEvent>[]
        : entries
              .where((entry) => entry.seq > afterSeq)
              .take(math.max(0, limit))
              .toList(growable: false);
    return InstanceEventBatch(
      latestSeq: seq,
      dropped: dropped,
      events: filtered,
    );
  }

  @override
  Future<void> start(String id, Network network) async {
    if (startError case final error?) throw error;
    started[id] = network;
  }

  @override
  Future<void> patchConfig(String id, Network previous, Network next) async {
    if (patchError case final error?) throw error;
    final plan = planNetworkConfigPatch(previous, next);
    if (plan.kind == NetworkApplyKind.restartRequired) {
      throw StateError('Network $id requires a restart to apply these changes');
    }
    patched.add((id: id, previous: previous, next: next, patch: plan.patch));
    if (started.containsKey(id)) started[id] = next;
  }

  @override
  Future<void> stop(List<String> ids) async {
    stopped.addAll(ids);
    for (final id in ids) {
      started.remove(id);
      _events.remove(id);
      _latestSeq.remove(id);
    }
  }

  @override
  Future<AclStats?> getAclStats(String id) async => aclStats[id];

  /// Appends a monotonic [RuntimeLogEntry] to the simulated runtime log buffer.
  RuntimeLogEntry pushRuntimeLog({
    RuntimeLogLevel level = RuntimeLogLevel.info,
    String target = 'CORE',
    String message = 'entry',
    int? timestampMs,
  }) {
    _latestLogSeq++;
    final entry = RuntimeLogEntry(
      seq: _latestLogSeq,
      timestampMs:
          timestampMs ?? DateTime.utc(2024, 1, 1).millisecondsSinceEpoch,
      level: level,
      target: target,
      message: message,
    );
    _runtimeLogs.add(entry);
    return entry;
  }

  /// Drops older simulated runtime log entries to emulate ring-buffer eviction.
  void dropRuntimeLogsBefore(int seq) {
    _runtimeLogs.removeWhere((entry) => entry.seq < seq);
  }

  @override
  Future<void> recoverSystemDns() async {
    recoverCalls++;
    if (recoverError case final error?) throw error;
  }

  @override
  Future<void> setLogLevel(RuntimeLogLevel level) async {
    if (setLogLevelError case final error?) throw error;
    logLevels.add(level);
  }

  @override
  Future<RuntimeLogBatch> drainRuntimeLogs({
    int afterSeq = 0,
    int limit = 200,
  }) async {
    final dropped =
        _runtimeLogs.isNotEmpty && _runtimeLogs.first.seq > afterSeq + 1;
    final entries = limit <= 0
        ? const <RuntimeLogEntry>[]
        : _runtimeLogs
              .where((entry) => entry.seq > afterSeq)
              .take(math.max(0, limit))
              .toList(growable: false);
    return RuntimeLogBatch(
      latestSeq: _latestLogSeq,
      dropped: dropped,
      entries: entries,
    );
  }

  @override
  Future<TunAccess> tunAccess(Network network) async => access;

  @override
  Future<void> dispose() async {
    await _changes.close();
    status.dispose();
  }
}

/// A backend that counts its collections and event calls, and can fail them.
class CountingBackend extends FakeBackend {
  CountingBackend({super.collected, this.failCollect = false});

  /// Whether [collectInfos] and [collectInstanceInfo] throw instead of returning.
  final bool failCollect;

  /// How often [collectInfos] was called.
  int collects = 0;

  /// How often [collectInstanceInfo] was called.
  int collectInstanceCalls = 0;

  /// How often [drainInstanceEvents] was called.
  int drainEventCalls = 0;

  @override
  Future<Map<String, Map<String, Object?>>> collectInfos() async {
    collects++;
    if (failCollect) throw Exception('boom');
    return super.collectInfos();
  }

  @override
  Future<Map<String, Object?>?> collectInstanceInfo(String id) async {
    collectInstanceCalls++;
    if (failCollect) throw Exception('boom');
    return super.collectInstanceInfo(id);
  }

  @override
  Future<InstanceEventBatch?> drainInstanceEvents(
    String id, {
    int afterSeq = 0,
    int limit = 200,
  }) async {
    drainEventCalls++;
    return super.drainInstanceEvents(id, afterSeq: afterSeq, limit: limit);
  }
}
