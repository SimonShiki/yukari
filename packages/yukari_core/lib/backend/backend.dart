import 'package:signals/signals.dart';

import '../models/models.dart';

/// Runs EasyTier network instances for the app.
///
/// The app talks to every backend the same way: in process through FFI
/// (`FfiBackend`, `AndroidBackend`), or through the privileged background
/// service (`ServiceBackend`). The service itself serves an `FfiBackend`, so
/// both sides share one contract. Instances are keyed by their saved network
/// id.
abstract class NetworkBackend {
  BackendKind get kind;

  /// Whether the backend can currently take requests.
  ReadonlySignal<BackendStatus> get status;

  /// Checks again whether the backend can take requests.
  Future<void> retry() async {}

  /// Notifies the backend whether the host app is in the foreground.
  void setAppForeground(bool foreground) {}

  /// Fires when any instance starts, stops, or emits a runtime event.
  Stream<void> get instanceChanges => const Stream<void>.empty();

  /// Raw EasyTier information of the running instances, keyed by network id.
  Future<Map<String, Map<String, Object?>>> collectInfos();

  /// Raw EasyTier information for one running instance [id], or null when not
  /// running.
  Future<Map<String, Object?>?> collectInstanceInfo(String id) async =>
      (await collectInfos())[id];

  /// Drains buffered events newer than [afterSeq] for instance [id], or null
  /// when unsupported or the instance is not running.
  Future<InstanceEventBatch?> drainInstanceEvents(
    String id, {
    int afterSeq = 0,
    int limit = 200,
  }) async => null;

  /// Starts the saved network [id], completing once the instance is up.
  ///
  /// Throws when EasyTier rejects the network. Later failures show in the
  /// information [collectInfos] reports.
  Future<void> start(String id, Network network);

  /// Hot-patches a running instance [id] from [previous] to [next] without
  /// restarting it.
  ///
  /// Local-only changes (such as [Network.autoStart]) leave EasyTier
  /// untouched. Throws [StateError] (or [RpcException] in the background
  /// service) when the diff requires a restart, or when EasyTier rejects it.
  Future<void> patchConfig(String id, Network previous, Network next);

  /// Stops the instances with [ids].
  Future<void> stop(List<String> ids);

  /// Runtime ACL statistics for running instance [id], or null when
  /// unsupported or unavailable.
  Future<AclStats?> getAclStats(String id) async => null;

  /// Whether [network] may create its TUN device, asking the user if needed.
  Future<TunAccess> tunAccess(Network network);

  /// Applies Android per-app proxy rules for [config] when supported.
  Future<void> applyAppProxy(AppProxyConfig config) async {}

  /// Recovers any leftover system DNS changes after an unclean shutdown.
  Future<void> recoverSystemDns() async {}

  /// Updates the process-wide EasyTier runtime log level when supported.
  Future<void> setLogLevel(RuntimeLogLevel level) async {}

  /// Drains buffered process-wide EasyTier runtime log records newer than
  /// [afterSeq], returning an empty batch when unsupported.
  Future<RuntimeLogBatch> drainRuntimeLogs({
    int afterSeq = 0,
    int limit = 200,
  }) async => RuntimeLogBatch.empty;

  /// Probes NAT type and public addresses through EasyTier's STUN detector.
  Future<NatProbe> probeNat({
    List<String> udpServers = const [],
    List<String> tcpServers = const [],
    Duration timeout = const Duration(seconds: 10),
  }) async => const NatProbe();

  /// Whether [elevate] can grant missing privileges on this platform.
  bool get canElevate => false;

  /// Relaunches the app with the privileges TUN devices need.
  ///
  /// Returns true when an elevated instance was launched, which then takes
  /// over from this one.
  Future<bool> elevate() async => false;

  /// The running instances among [networks], keyed by network id.
  Future<Map<String, Instance>> collect(Map<String, Network> networks) async =>
      hydrateInstances(networks, await collectInfos());

  /// Releases the backend, and [status] with it: in-process backends stop
  /// their instances, and nothing may write the status afterwards.
  Future<void> dispose();
}

/// Matches EasyTier [infos], keyed by network id, to saved [networks].
Map<String, Instance> hydrateInstances(
  Map<String, Network> networks,
  Map<String, Map<String, Object?>> infos,
) => {
  for (final MapEntry(:key, :value) in networks.entries)
    if (infos[key] case final info?)
      key: Instance.fromJsonAndNetwork(info, value),
};
