import 'dart:io';

import 'package:signals/signals.dart';
import 'package:test/test.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/backend/ipc/ipc_endpoint.dart';
import 'package:yukari_core/backend/ipc/ipc_server.dart';
import 'package:yukari_core/backend/service_backend.dart';
import 'package:yukari_core/daemon/service_daemon.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/storage/network_store.dart';

final class _FakeBackend extends NetworkBackend {
  _FakeBackend(this.onProbeNat);

  final Future<NatProbe> Function({
    List<String> udpServers,
    List<String> tcpServers,
    Duration timeout,
  })
  onProbeNat;

  final _status = signal(BackendStatus.ready);

  @override
  BackendKind get kind => BackendKind.ffi;

  @override
  ReadonlySignal<BackendStatus> get status => _status;

  @override
  Future<Map<String, Map<String, Object?>>> collectInfos() async => const {};

  @override
  Future<void> start(String id, Network network) async {}

  @override
  Future<void> patchConfig(String id, Network previous, Network next) async {}

  @override
  Future<void> stop(List<String> ids) async {}

  @override
  Future<TunAccess> tunAccess(Network network) async => TunAccess.granted;

  @override
  Future<NatProbe> probeNat({
    List<String> udpServers = const [],
    List<String> tcpServers = const [],
    Duration timeout = const Duration(seconds: 10),
  }) => onProbeNat(
    udpServers: udpServers,
    tcpServers: tcpServers,
    timeout: timeout,
  );

  @override
  Future<void> dispose() async => _status.dispose();
}

void main() {
  group('NatProbe.fromJson', () {
    test('parses integer EasyTier StunInfo JSON from FFI', () {
      final probe = NatProbe.fromJson({
        'udp_nat_type': NatType.fullCone.index,
        'tcp_nat_type': NatType.portRestricted.index,
        'public_ip': ['2001:db8::1', '203.0.113.7', '  ', 42],
        'min_port': 10000,
        'max_port': 10002,
      });

      expect(probe.natType, NatType.fullCone);
      expect(probe.tcpNatType, NatType.portRestricted);
      expect(probe.publicAddresses, ['2001:db8::1', '203.0.113.7']);
      expect(probe.publicAddress, '203.0.113.7');
    });

    test('parses string enum names from running instance stun_info', () {
      final probe = NatProbe.fromJson({
        'udp_nat_type': 'SymmetricEasyInc',
        'tcp_nat_type': 'OpenInternet',
        'public_ip': ['2001:db8::42'],
      });

      expect(probe.natType, NatType.symmetricEasyIncrement);
      expect(probe.tcpNatType, NatType.openInternet);
      expect(probe.publicAddress, '2001:db8::42');
    });

    test('defaults missing or invalid values to unknown and empty', () {
      final probe = NatProbe.fromJson({
        'udp_nat_type': 999,
        'tcp_nat_type': 'NotARealNat',
      });

      expect(probe.natType, NatType.unknown);
      expect(probe.tcpNatType, NatType.unknown);
      expect(probe.publicAddresses, isEmpty);
      expect(probe.publicAddress, isNull);
    });

    test('round-trips via toJson', () {
      const original = NatProbe(
        publicAddresses: ['198.51.100.2'],
        natType: NatType.restricted,
        tcpNatType: NatType.openInternet,
      );
      final decoded = NatProbe.fromJson(original.toJson());
      expect(decoded.publicAddresses, original.publicAddresses);
      expect(decoded.natType, original.natType);
      expect(decoded.tcpNatType, original.tcpNatType);
    });
  });

  test('Instance.fromJsonAndNetwork parses my_node_info.stun_info', () {
    final instance = Instance.fromJsonAndNetwork({
      'running': true,
      'my_node_info': {
        'peer_id': 1,
        'hostname': 'local-node',
        'stun_info': {
          'udp_nat_type': 'FullCone',
          'tcp_nat_type': 'Restricted',
          'public_ip': ['203.0.113.9'],
        },
      },
    }, Network(networkName: 'demo'));

    expect(instance.stunInfo, isNotNull);
    expect(instance.stunInfo!.natType, NatType.fullCone);
    expect(instance.stunInfo!.tcpNatType, NatType.restricted);
    expect(instance.stunInfo!.publicAddress, '203.0.113.9');
    expect(instance.myself?.natType, NatType.fullCone);
  });

  test('ServiceBackend delegates probeNat over IPC to ServiceDaemon', () async {
    final tempDir = await Directory.systemTemp.createTemp('yukari_stun_ipc_');
    addTearDown(() => tempDir.delete(recursive: true));

    List<String>? seenUdp;
    List<String>? seenTcp;
    Duration? seenTimeout;

    final fakeBackend = _FakeBackend(({
      List<String> udpServers = const [],
      List<String> tcpServers = const [],
      Duration timeout = const Duration(seconds: 10),
    }) async {
      seenUdp = udpServers;
      seenTcp = tcpServers;
      seenTimeout = timeout;
      return const NatProbe(
        publicAddresses: ['203.0.113.7'],
        natType: NatType.fullCone,
        tcpNatType: NatType.openInternet,
      );
    });

    final daemon = ServiceDaemon(
      store: NetworkStore.inDirectory(tempDir.path, readOnly: true),
      backend: fakeBackend,
      log: (_) {},
    );
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    await daemon.start(socket, token: 'secret');
    addTearDown(daemon.stop);

    final client = ServiceBackend(
      () async => IpcEndpoint(
        InternetAddress.loopbackIPv4,
        socket.port,
        token: 'secret',
      ),
      autoConnect: false,
    );
    addTearDown(client.dispose);

    final result = await client.probeNat(
      udpServers: const ['stun.example.org:3478'],
      tcpServers: const ['stun-tcp.example.org:3478'],
      timeout: const Duration(seconds: 4),
    );

    expect(seenUdp, ['stun.example.org:3478']);
    expect(seenTcp, ['stun-tcp.example.org:3478']);
    expect(seenTimeout, const Duration(seconds: 4));
    expect(result.natType, NatType.fullCone);
    expect(result.tcpNatType, NatType.openInternet);
    expect(result.publicAddress, '203.0.113.7');
  });

  test(
    'ServiceBackend returns unknown NatProbe when daemon lacks probeNat',
    () async {
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final server = IpcServer(socket, methods: const {}, token: 'secret');
      addTearDown(server.close);

      final client = ServiceBackend(
        () async => IpcEndpoint(
          InternetAddress.loopbackIPv4,
          socket.port,
          token: 'secret',
        ),
        autoConnect: false,
      );
      addTearDown(client.dispose);

      final result = await client.probeNat();
      expect(result.natType, NatType.unknown);
      expect(result.publicAddresses, isEmpty);
    },
  );
}
