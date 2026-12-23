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
  Object? startError;
  Object? patchError;
  Object? recoverError;
  int recoverCalls = 0;
  TunAccess access = TunAccess.granted;

  @override
  BackendKind get kind => BackendKind.ffi;

  @override
  final ReadonlySignal<BackendStatus> status = signal(BackendStatus.ready);

  @override
  Future<Map<String, Map<String, Object?>>> collectInfos() async =>
      collected?.call() ??
      {
        for (final id in started.keys) id: {'running': true},
      };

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
    started.removeWhere((id, _) => ids.contains(id));
  }

  @override
  Future<AclStats?> getAclStats(String id) async => aclStats[id];

  @override
  Future<void> recoverSystemDns() async {
    recoverCalls++;
    if (recoverError case final error?) throw error;
  }

  @override
  Future<TunAccess> tunAccess(Network network) async => access;

  @override
  Future<void> dispose() async => status.dispose();
}

/// A backend that counts its collections, and can be made to fail them.
class CountingBackend extends FakeBackend {
  CountingBackend({super.collected, this.failCollect = false});

  /// Whether [collectInfos] throws instead of returning.
  final bool failCollect;

  /// How often [collectInfos] was called.
  int collects = 0;

  @override
  Future<Map<String, Map<String, Object?>>> collectInfos() async {
    collects++;
    if (failCollect) throw Exception('boom');
    return super.collectInfos();
  }
}
