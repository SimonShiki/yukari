import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/daemon/network_policy.dart';
import 'package:yukari_core/models/instance.dart';
import 'package:yukari_core/views/network_resolver.dart';
import 'package:yukari_core/views/network_views.dart';

import '../environment.dart';
import '../errors.dart';

/// Lists all saved networks merged with current running instance state.
Future<List<NetworkListItemView>> listNetworks(
  YukariEnvironment env, {
  NetworkBackend? backend,
}) async {
  Future<List<NetworkListItemView>> run(NetworkBackend activeBackend) async {
    final networks = await env.store().load();
    final instances = await activeBackend.collect(networks);
    return [
      for (final entry in networks.entries)
        NetworkListItemView.fromEntry(
          entry.key,
          entry.value,
          instances[entry.key],
        ),
    ];
  }

  if (backend != null) return run(backend);
  return env.withBackend(run);
}

/// Returns redacted details and runtime state for [query].
Future<NetworkInspectView> inspectNetwork(
  YukariEnvironment env,
  String query, {
  NetworkBackend? backend,
  bool includeEvents = true,
  int maxEvents = 20,
}) async {
  Future<NetworkInspectView> run(NetworkBackend activeBackend) async {
    final networks = await env.store().load();
    final resolved = resolveNetwork(networks, query);
    final instances = await activeBackend.collect({
      resolved.id: resolved.network,
    });
    return NetworkInspectView.fromEntry(
      resolved.id,
      resolved.network,
      instances[resolved.id],
      includeEvents: includeEvents,
      maxEvents: maxEvents,
    );
  }

  if (backend != null) return run(backend);
  return env.withBackend(run);
}

/// Returns peer views for [query].
Future<({String id, String networkName, String status, List<PeerView> peers})>
listPeers(
  YukariEnvironment env,
  String query, {
  NetworkBackend? backend,
}) async {
  final view = await inspectNetwork(
    env,
    query,
    backend: backend,
    includeEvents: false,
    maxEvents: 0,
  );
  return (
    id: view.id,
    networkName: view.networkName,
    status: view.status,
    peers: view.peers,
  );
}

/// Runs local `privilegedSetting()` pre-check then starts [query] via IPC.
Future<ResolvedNetwork> startNetwork(
  YukariEnvironment env,
  String query, {
  NetworkBackend? backend,
}) async {
  Future<ResolvedNetwork> run(NetworkBackend activeBackend) async {
    final networks = await env.store().load();
    final resolved = resolveNetwork(networks, query);
    if (privilegedSetting(resolved.network) case final reason?) {
      throw PolicyViolationException(
        networkId: resolved.id,
        networkName: resolved.network.networkName,
        reason: reason,
      );
    }
    await activeBackend.start(resolved.id, resolved.network);
    return resolved;
  }

  if (backend != null) return run(backend);
  return env.withBackend(run);
}

/// Stops either all running networks (when [all] is true) or [queries].
Future<List<String>> stopNetworks(
  YukariEnvironment env, {
  List<String> queries = const [],
  bool all = false,
  NetworkBackend? backend,
}) async {
  Future<List<String>> run(NetworkBackend activeBackend) async {
    final networks = await env.store().load();
    final List<String> ids;
    if (all) {
      final instances = await activeBackend.collect(networks);
      ids = [
        for (final entry in instances.entries)
          if (entry.value.status != InstanceStatus.stopped) entry.key,
      ];
    } else {
      final seen = <String>{};
      ids = [
        for (final query in queries)
          if (seen.add(resolveNetwork(networks, query).id))
            resolveNetwork(networks, query).id,
      ];
    }
    if (ids.isNotEmpty) {
      await activeBackend.stop(ids);
    }
    return ids;
  }

  if (backend != null) return run(backend);
  return env.withBackend(run);
}

/// Runs local `privilegedSetting()` pre-check then stops and restarts [query].
Future<ResolvedNetwork> restartNetwork(
  YukariEnvironment env,
  String query, {
  NetworkBackend? backend,
}) async {
  Future<ResolvedNetwork> run(NetworkBackend activeBackend) async {
    final networks = await env.store().load();
    final resolved = resolveNetwork(networks, query);
    if (privilegedSetting(resolved.network) case final reason?) {
      throw PolicyViolationException(
        networkId: resolved.id,
        networkName: resolved.network.networkName,
        reason: reason,
      );
    }
    await activeBackend.stop([resolved.id]);
    await activeBackend.start(resolved.id, resolved.network);
    return resolved;
  }

  if (backend != null) return run(backend);
  return env.withBackend(run);
}
