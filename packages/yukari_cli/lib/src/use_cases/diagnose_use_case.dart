import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/backend/service_backend.dart';
import 'package:yukari_core/backend/service_version.dart';
import 'package:yukari_core/daemon/network_policy.dart';
import 'package:yukari_core/diagnostics/network_conflicts.dart';
import 'package:yukari_core/models/instance.dart';
import 'package:yukari_core/models/network.dart';
import 'package:yukari_core/models/peer.dart';
import 'package:yukari_core/views/network_resolver.dart';

import '../environment.dart';

/// Connectivity and configuration diagnostic report.
final class DiagnoseReport {
  const DiagnoseReport({
    required this.healthy,
    required this.scope,
    required this.serviceReachable,
    required this.serviceVersion,
    required this.expectedServiceVersion,
    required this.serviceError,
    required this.savedNetworkCount,
    required this.runningInstanceCount,
    required this.portConflicts,
    required this.policyViolations,
    required this.failedInstances,
    required this.totalRemotePeers,
    required this.directPeers,
    required this.relayPeers,
    required this.relayRatio,
    required this.natPublicAddress,
    required this.natType,
    required this.findings,
  });

  final bool healthy;
  final String scope;
  final bool serviceReachable;
  final int? serviceVersion;
  final int expectedServiceVersion;
  final String? serviceError;
  final int savedNetworkCount;
  final int runningInstanceCount;
  final List<NetworkPortConflict> portConflicts;
  final List<Map<String, String>> policyViolations;
  final List<Map<String, String>> failedInstances;
  final int totalRemotePeers;
  final int directPeers;
  final int relayPeers;
  final double relayRatio;
  final String? natPublicAddress;
  final String? natType;
  final List<String> findings;

  Map<String, Object?> toJson() => {
    'healthy': healthy,
    'scope': scope,
    'service': {
      'reachable': serviceReachable,
      'serviceVersion': serviceVersion,
      'expectedServiceVersion': expectedServiceVersion,
      if (serviceError != null) 'error': serviceError,
    },
    'savedNetworkCount': savedNetworkCount,
    'runningInstanceCount': runningInstanceCount,
    'portConflicts': [for (final c in portConflicts) c.toJson()],
    'policyViolations': policyViolations,
    'failedInstances': failedInstances,
    'relaySummary': {
      'totalRemotePeers': totalRemotePeers,
      'directPeers': directPeers,
      'relayPeers': relayPeers,
      'relayRatio': relayRatio,
    },
    'natProbe': natType == null
        ? null
        : {'publicAddress': natPublicAddress, 'natType': natType},
    'findings': findings,
  };
}

/// Runs connectivity, port conflict, policy, and optional STUN diagnostics.
Future<DiagnoseReport> diagnoseConnectivity(
  YukariEnvironment env, {
  String? networkQuery,
  bool probeNat = false,
  NetworkBackend? backend,
}) async {
  Future<DiagnoseReport> run(NetworkBackend activeBackend) async {
    final allNetworks = await env.store().load();
    final Map<String, Network> targets;
    final String scope;
    if (networkQuery != null && networkQuery.trim().isNotEmpty) {
      final resolved = resolveNetwork(allNetworks, networkQuery.trim());
      targets = {resolved.id: resolved.network};
      scope = resolved.id;
    } else {
      targets = allNetworks;
      scope = 'all';
    }

    var reachable = true;
    int? runningVersion;
    String? serviceError;
    Map<String, Instance> instances = const {};
    try {
      instances = await activeBackend.collect(targets);
      runningVersion = await env.readServiceVersion(env.dataDir);
    } on ServiceUnavailableException catch (error) {
      reachable = false;
      serviceError = error.toString();
    }

    final conflicts = scope == 'all'
        ? auditAllPortConflicts(allNetworks)
        : auditNetworkPortConflicts(
            targets.values.single,
            networkId: targets.keys.single,
            otherNetworks: allNetworks,
          );

    final policyViolations = <Map<String, String>>[
      for (final entry in targets.entries)
        if (privilegedSetting(entry.value) case final reason?)
          {
            'networkId': entry.key,
            'networkName': entry.value.networkName,
            'reason': reason,
          },
    ];

    final failedInstances = <Map<String, String>>[
      for (final entry in instances.entries)
        if (entry.value.status == InstanceStatus.failed)
          {
            'networkId': entry.key,
            'networkName': entry.value.network.networkName,
            'error': entry.value.errorMessage ?? 'unknown error',
          },
    ];

    var directPeers = 0;
    var relayPeers = 0;
    var runningCount = 0;
    for (final instance in instances.values) {
      if (instance.status == InstanceStatus.running) runningCount++;
      for (final peer in instance.peers) {
        if (peer.connectionType == PeerConnectionType.direct) {
          directPeers++;
        } else if (peer.connectionType == PeerConnectionType.relay) {
          relayPeers++;
        }
      }
    }
    final totalRemote = directPeers + relayPeers;
    final relayRatio = totalRemote == 0
        ? 0.0
        : double.parse((relayPeers / totalRemote).toStringAsFixed(3));

    String? natPublicAddress;
    String? natType;
    String? natProbeError;
    if (probeNat) {
      try {
        final probe = await env.probeNat();
        natPublicAddress = probe.publicAddress;
        natType = probe.natType.name;
      } catch (error) {
        natProbeError = error.toString();
      }
    }

    final findings = <String>[
      if (!reachable) 'Background service is unreachable.',
      if (conflicts.isNotEmpty)
        'Detected ${conflicts.length} local port conflict(s).',
      if (policyViolations.isNotEmpty)
        'Detected ${policyViolations.length} privileged policy violation(s).',
      if (failedInstances.isNotEmpty)
        'Detected ${failedInstances.length} failed instance(s).',
      if (relayPeers > 0)
        '$relayPeers of $totalRemote remote peer(s) are using relay.',
      if (natProbeError != null) 'STUN NAT probe failed: $natProbeError',
    ];

    return DiagnoseReport(
      healthy:
          reachable &&
          conflicts.isEmpty &&
          policyViolations.isEmpty &&
          failedInstances.isEmpty,
      scope: scope,
      serviceReachable: reachable,
      serviceVersion: runningVersion,
      expectedServiceVersion: serviceVersion,
      serviceError: serviceError,
      savedNetworkCount: targets.length,
      runningInstanceCount: runningCount,
      portConflicts: conflicts,
      policyViolations: policyViolations,
      failedInstances: failedInstances,
      totalRemotePeers: totalRemote,
      directPeers: directPeers,
      relayPeers: relayPeers,
      relayRatio: relayRatio,
      natPublicAddress: natPublicAddress,
      natType: natType,
      findings: findings,
    );
  }

  if (backend != null) return run(backend);
  return env.withBackend(run);
}
