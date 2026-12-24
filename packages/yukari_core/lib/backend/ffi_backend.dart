import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:signals/signals.dart';

import '../bindings/easytier_ffi_exception.dart';
import '../bindings/easytier_ffi_native.dart' as native;
import '../models/models.dart';
import '../utils/easytier_config_serializer.dart';
import '../utils/network_config_patch.dart';
import 'backend.dart';
import 'ffi_event_notifier.dart';
import 'ffi_worker.dart';
import 'privilege.dart';

/// Runs instances inside this process through the EasyTier FFI library.
///
/// The app uses it directly, and the background service serves it to the
/// app over IPC. Blocking FFI calls run sequentially on a persistent
/// [FfiWorker] isolate.
class FfiBackend extends NetworkBackend {
  FfiBackend({FfiEventNotifier? eventNotifier})
    : _eventNotifier = eventNotifier ?? FfiEventNotifier.shared;

  final FfiEventNotifier _eventNotifier;
  FfiWorker? _worker;
  StreamController<void>? _changes;
  StreamSubscription<void>? _notifierSub;
  bool _disposed = false;

  @override
  BackendKind get kind => BackendKind.ffi;

  @override
  final ReadonlySignal<BackendStatus> status = signal(BackendStatus.ready);

  @override
  Stream<void> get instanceChanges {
    if (_disposed) return const Stream<void>.empty();
    final controller = _changes ??= StreamController<void>.broadcast(
      onListen: _subscribeNotifier,
      onCancel: _unsubscribeNotifier,
    );
    return controller.stream;
  }

  /// Runs a sendable zero-arg FFI [task] on this backend's persistent worker.
  Future<R> runOnWorker<R>(R Function() task) =>
      (_worker ??= FfiWorker()).run<R>(task);

  /// Runs a top-level or static FFI function [fn] with [arg] on this backend's
  /// persistent worker without capturing `this`.
  Future<R> runOnWorkerWith<R, A>(R Function(A) fn, A arg) =>
      (_worker ??= FfiWorker()).runWith<R, A>(fn, arg);

  @override
  Future<Map<String, Map<String, Object?>>> collectInfos() =>
      runOnWorker(native.collectNetworkInfos);

  @override
  Future<Map<String, Object?>?> collectInstanceInfo(String id) =>
      runOnWorkerWith(native.collectInstanceInfo, id);

  @override
  Future<List<InstanceSummary>> listInstances() =>
      runOnWorker(native.listInstances);

  @override
  Future<InstanceEventBatch?> drainInstanceEvents(
    String id, {
    int afterSeq = 0,
    int limit = 200,
  }) => runOnWorkerWith(_drainEvents, (id, afterSeq, limit));

  /// EasyTier starts the instance in the background and returns, or throws
  /// when it rejects the configuration or the id is already running.
  @override
  Future<void> start(String id, Network network) {
    if (_disposed) return Future.error(StateError('Backend disposed'));
    return runInstance(_instanceConfig(id, network));
  }

  @override
  Future<void> patchConfig(String id, Network previous, Network next) async {
    if (_disposed) throw StateError('Backend disposed');
    final plan = planNetworkConfigPatch(previous, next);
    switch (plan.kind) {
      case NetworkApplyKind.none:
      case NetworkApplyKind.localOnly:
        return;
      case NetworkApplyKind.restartRequired:
        throw StateError(
          'Network $id requires a restart to apply these changes',
        );
      case NetworkApplyKind.hotPatch:
        await patchInstanceConfig(id, plan.patch!);
    }
  }

  /// Applies [patch] to the running instance [id] on the worker isolate.
  /// Overridable, so backends can be exercised without the EasyTier library.
  Future<void> patchInstanceConfig(String id, Map<String, Object?> patch) =>
      runOnWorkerWith(_patchInstance, (id, patch));

  @override
  Future<AclStats?> getAclStats(String id) async {
    if (_disposed) return null;
    try {
      final raw = await fetchInstanceAclStats(id);
      return raw == null ? null : AclStats.fromJson(raw);
    } on EasyTierFfiException catch (error) {
      if (error.message.contains('No instance matches the selector')) {
        return null;
      }
      rethrow;
    }
  }

  /// Queries raw ACL statistics for running instance [id] on the worker
  /// isolate. Overridable for tests without the EasyTier library.
  Future<Map<String, Object?>?> fetchInstanceAclStats(String id) =>
      runOnWorkerWith(native.getAclStats, id);

  @override
  Future<void> stop(List<String> ids) => deleteInstances(ids);

  /// Runs [config] through EasyTier on the worker isolate. Overridable for
  /// tests without the EasyTier library.
  Future<void> runInstance(String config) =>
      runOnWorkerWith(native.runNetworkInstance, config);

  /// Stops the instances with [ids]. Overridable for tests without the
  /// EasyTier library.
  Future<void> deleteInstances(List<String> ids) => ids.isEmpty
      ? Future.value()
      : runOnWorkerWith(native.deleteNetworkInstances, ids);

  /// Stops all running owned instances. Overridable for tests without the
  /// EasyTier library.
  Future<void> stopAllInstances() =>
      runOnWorker(native.stopAllNetworkInstances);

  @override
  Future<void> recoverSystemDns() => runOnWorker(native.recoverSystemDns);

  @override
  Future<TunAccess> tunAccess(Network network) async =>
      network.flags.noTun || canCreateTun()
      ? TunAccess.granted
      : TunAccess.elevationRequired;

  @override
  bool get canElevate => Platform.isWindows;

  @override
  Future<bool> elevate() => relaunchElevated();

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await stopAllInstances();
    } finally {
      await _notifierSub?.cancel();
      _notifierSub = null;
      await _changes?.close();
      _changes = null;
      await _worker?.dispose();
      _worker = null;
      // A stop that throws must not leak the status signal.
      status.dispose();
    }
  }

  void _subscribeNotifier() {
    if (_disposed || _notifierSub != null) return;
    _notifierSub = _eventNotifier.changes.listen((_) {
      final controller = _changes;
      if (controller != null && !controller.isClosed && controller.hasListener) {
        controller.add(null);
      }
    });
  }

  void _unsubscribeNotifier() {
    final sub = _notifierSub;
    _notifierSub = null;
    if (sub != null) unawaited(sub.cancel());
  }
}

void _patchInstance((String, Map<String, Object?>) args) =>
    native.patchNetworkConfig(args.$1, args.$2);

InstanceEventBatch? _drainEvents((String, int, int) args) =>
    native.drainInstanceEvents(args.$1, afterSeq: args.$2, limit: args.$3);

/// The instance's TOML; keying `instance_name` by [id] lets collect and stop
/// address the running instance directly even if the network is renamed.
String _instanceConfig(String id, Network network) =>
    'instance_name = ${jsonEncode(id)}\n'
    '${network.toEasyTierToml()}';
