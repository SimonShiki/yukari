import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:signals/signals.dart';

import '../bindings/easytier_ffi_exception.dart';
import '../bindings/easytier_ffi_native.dart' as native;
import '../models/models.dart';
import '../utils/easytier_config_serializer.dart';
import '../utils/network_config_patch.dart';
import 'backend.dart';
import 'ffi_event_notifier.dart';
import 'privilege.dart';

/// Runs instances inside this process through the EasyTier FFI library.
///
/// The app uses it directly, and the background service serves it to the
/// app over IPC. FFI calls run on helper isolates.
class FfiBackend extends NetworkBackend {
  FfiBackend({FfiEventNotifier? eventNotifier})
    : _eventNotifier = eventNotifier ?? FfiEventNotifier.shared;

  final FfiEventNotifier _eventNotifier;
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

  @override
  Future<Map<String, Map<String, Object?>>> collectInfos() =>
      Isolate.run(native.collectNetworkInfos);

  @override
  Future<Map<String, Object?>?> collectInstanceInfo(String id) =>
      Isolate.run(() => native.collectInstanceInfo(id));

  @override
  Future<InstanceEventBatch?> drainInstanceEvents(
    String id, {
    int afterSeq = 0,
    int limit = 200,
  }) => Isolate.run(
    () => native.drainInstanceEvents(id, afterSeq: afterSeq, limit: limit),
  );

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

  /// Applies [patch] to the running instance [id] in a helper isolate.
  /// Overridable, so backends can be exercised without the EasyTier library.
  Future<void> patchInstanceConfig(String id, Map<String, Object?> patch) =>
      Isolate.run(() => native.patchNetworkConfig(id, patch));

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

  /// Queries raw ACL statistics for running instance [id] in a helper isolate.
  /// Overridable, so backends can be exercised without the EasyTier library.
  Future<Map<String, Object?>?> fetchInstanceAclStats(String id) =>
      Isolate.run(() => native.getAclStats(id));

  @override
  Future<void> stop(List<String> ids) => deleteInstances(ids);

  /// Runs [config] through EasyTier in a helper isolate. Overridable, so an
  /// in-process backend can be exercised without the EasyTier library.
  Future<void> runInstance(String config) =>
      Isolate.run(() => native.runNetworkInstance(config));

  /// Stops the instances with [ids]. Overridable, so an in-process backend
  /// can be exercised without the EasyTier library.
  Future<void> deleteInstances(List<String> ids) => ids.isEmpty
      ? Future.value()
      : Isolate.run(() => native.deleteNetworkInstances(ids));

  /// Stops all running owned instances. Overridable, so an in-process
  /// backend can be exercised without the EasyTier library.
  Future<void> stopAllInstances() =>
      Isolate.run(native.stopAllNetworkInstances);

  @override
  Future<void> recoverSystemDns() => Isolate.run(native.recoverSystemDns);

  @override
  Future<void> setLogLevel(RuntimeLogLevel level) {
    if (_disposed) return Future.error(StateError('Backend disposed'));
    return Isolate.run(() => native.setLogLevel(level));
  }

  @override
  Future<RuntimeLogBatch> drainRuntimeLogs({
    int afterSeq = 0,
    int limit = 200,
  }) {
    if (_disposed) return Future.error(StateError('Backend disposed'));
    return Isolate.run(
      () => native.drainRuntimeLogs(afterSeq: afterSeq, limit: limit),
    );
  }

  @override
  Future<NatProbe> probeNat({
    List<String> udpServers = const [],
    List<String> tcpServers = const [],
    Duration timeout = const Duration(seconds: 10),
  }) {
    if (_disposed) return Future.error(StateError('Backend disposed'));
    return Isolate.run(
      () => native.probeNat(
        udpServers: udpServers,
        tcpServers: tcpServers,
        timeout: timeout,
      ),
    );
  }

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
      // A stop that throws must not leak the status signal.
      status.dispose();
    }
  }

  void _subscribeNotifier() {
    if (_disposed || _notifierSub != null) return;
    _notifierSub = _eventNotifier.changes.listen((_) {
      final controller = _changes;
      if (controller != null &&
          !controller.isClosed &&
          controller.hasListener) {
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

/// The instance's TOML; keying `instance_name` by [id] lets collect and stop
/// address the running instance directly even if the network is renamed.
String _instanceConfig(String id, Network network) =>
    'instance_name = ${jsonEncode(id)}\n'
    '${network.toEasyTierToml()}';
