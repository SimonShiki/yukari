import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/backend/service_backend.dart';
import 'package:yukari_core/backend/service_version.dart';
import 'package:yukari_core/models/instance.dart';
import 'package:yukari_core/views/network_views.dart';

import '../environment.dart';

/// Collects service reachability, version, and saved/running network summary.
Future<ServiceStatusView> getStatus(
  YukariEnvironment env, {
  NetworkBackend? backend,
}) async {
  Future<ServiceStatusView> run(NetworkBackend activeBackend) async {
    final networks = await env.store().load();
    try {
      final instances = await activeBackend.collect(networks);
      final serviceVer = await env.readServiceVersion(env.dataDir);
      var runningCount = 0;
      var failedCount = 0;
      final items = <NetworkListItemView>[];
      for (final entry in networks.entries) {
        final instance = instances[entry.key];
        if (instance?.status == InstanceStatus.running) runningCount++;
        if (instance?.status == InstanceStatus.failed) failedCount++;
        items.add(
          NetworkListItemView.fromEntry(entry.key, entry.value, instance),
        );
      }
      return ServiceStatusView(
        reachable: true,
        serviceVersion: serviceVer,
        expectedServiceVersion: serviceVersion,
        dataDir: env.dataDir,
        savedNetworkCount: networks.length,
        runningInstanceCount: runningCount,
        failedInstanceCount: failedCount,
        networks: items,
      );
    } on ServiceUnavailableException catch (error) {
      return ServiceStatusView(
        reachable: false,
        serviceVersion: null,
        expectedServiceVersion: serviceVersion,
        dataDir: env.dataDir,
        savedNetworkCount: networks.length,
        runningInstanceCount: 0,
        failedInstanceCount: 0,
        networks: [
          for (final entry in networks.entries)
            NetworkListItemView.fromEntry(entry.key, entry.value, null),
        ],
        error: error.toString(),
      );
    }
  }

  if (backend != null) return run(backend);
  return env.withBackend(run);
}
