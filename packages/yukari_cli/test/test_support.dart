import 'dart:io';

import 'package:signals/signals.dart';
import 'package:test/test.dart';
import 'package:yukari_cli/src/environment.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/backend/service_backend.dart';
import 'package:yukari_core/backend/service_version.dart';
import 'package:yukari_core/diagnostics/stun_probe.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/storage/network_store.dart';

/// Creates a temporary directory cleaned up after the test and returns its path.
String createTempDataDir() {
  final dir = Directory.systemTemp.createTempSync('yukari_cli_test_');
  addTearDown(() async {
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  });
  return dir.path;
}

/// Fake [NetworkBackend] for CLI and MCP tests.
final class FakeCliBackend extends NetworkBackend {
  FakeCliBackend({this.rawInfos = const {}, this.unavailable = false});

  final Map<String, Map<String, Object?>> rawInfos;
  bool unavailable;
  final started = <String, Network>{};
  final stopped = <String>[];
  bool disposed = false;

  @override
  BackendKind get kind => BackendKind.service;

  @override
  final ReadonlySignal<BackendStatus> status = signal(BackendStatus.ready);

  @override
  Future<Map<String, Map<String, Object?>>> collectInfos() async {
    if (unavailable) {
      throw const ServiceUnavailableException('connection refused');
    }
    return rawInfos;
  }

  @override
  Future<void> start(String id, Network network) async {
    if (unavailable) {
      throw const ServiceUnavailableException('connection refused');
    }
    started[id] = network;
  }

  @override
  Future<void> patchConfig(String id, Network previous, Network next) async {
    if (unavailable) {
      throw const ServiceUnavailableException('connection refused');
    }
  }

  @override
  Future<void> stop(List<String> ids) async {
    if (unavailable) {
      throw const ServiceUnavailableException('connection refused');
    }
    stopped.addAll(ids);
  }

  @override
  Future<TunAccess> tunAccess(Network network) async => TunAccess.granted;

  @override
  Future<void> dispose() async {
    disposed = true;
    status.dispose();
  }
}

/// Builds a [YukariEnvironment] backed by [dataDir] and [backend].
YukariEnvironment testEnvironment({
  required String dataDir,
  required FakeCliBackend backend,
  Future<NatProbe> Function()? probeNat,
  int? runningVersion = serviceVersion,
  void Function(String)? logError,
}) => YukariEnvironment(
  dataDir: dataDir,
  openStore: (dir) => NetworkStore.inDirectory(dir, readOnly: true),
  createBackend: (_) => backend,
  readServiceVersion: (_) async => backend.unavailable ? null : runningVersion,
  probeNat:
      probeNat ??
      () async => const NatProbe(
        publicAddress: '203.0.113.10',
        natType: NatType.fullCone,
      ),
  logError: logError ?? (_) {},
);

Map<String, Object?> sampleInstanceJson({
  bool running = true,
  String? errorMsg,
  List<String> events = const [],
  List<Map<String, Object?>> peers = const [],
}) => {
  'running': running,
  'error_msg': ?errorMsg,
  'events': events,
  'my_node_info': {
    'peer_id': 1001,
    'hostname': 'local-box',
    'version': '2.4.5',
    'virtual_ipv4': '10.144.0.1/24',
    'stun_info': {'udp_nat_type': 'FullCone'},
  },
  'peer_route_pairs': peers,
};

Map<String, Object?> samplePeerPair({
  required int peerId,
  required String hostname,
  required bool direct,
  int latencyUs = 12345,
  String ipv4 = '10.144.0.2/24',
}) => {
  'route': {
    'peer_id': peerId,
    'next_hop_peer_id': direct ? peerId : 9999,
    'hostname': hostname,
    'ipv4_addr': ipv4,
    'stun_info': {'udp_nat_type': 'PortRestricted'},
  },
  'peer': {
    'conns': [
      {
        'peer_identity_type': 'Admin',
        'secure_auth_level': 'NetworkSecretConfirmed',
        'tunnel': {'tunnel_type': 'tcp'},
        'stats': {
          'latency_us': latencyUs,
          'rx_bytes': 1024,
          'tx_bytes': 2048,
          'rx_packets': 10,
          'tx_packets': 20,
        },
        'fec': {'active': true, 'recovered': 3},
      },
    ],
  },
};
