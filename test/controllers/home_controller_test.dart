import 'dart:async';
import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:yukari/controllers/home/home_controller.dart';
import 'package:yukari/signals/backend.dart' as backend_signals;
import 'package:yukari_core/backend/service_version.dart' as service_meta;
import 'package:yukari_core/models/backend.dart';
import 'package:yukari_core/models/instance.dart';
import 'package:yukari_core/models/network.dart';
import 'package:yukari_core/models/peer.dart';
import 'package:yukari/signals/networks.dart' as saved;
import 'package:yukari_core/models/nat_probe.dart';

import '../fake_backend.dart';
import '../networks_fixture.dart';
import '../system/instance_info.dart';

void main() {
  setUp(seedNetworks);

  HomeController controller({
    required FakeBackend backend,
    Future<NatProbe> Function()? probe,
    Future<int?> Function()? service,
  }) {
    final created = HomeController(
      backend: backend,
      probe:
          probe ??
          () async => const NatProbe(
            publicAddresses: ['203.0.113.7'],
            natType: NatType.portRestricted,
          ),
      probeServiceVersion: service ?? () async => 1,
    );
    addTearDown(created.dispose);
    return created;
  }

  test('reads instances and the Magic DNS host', () async {
    final network = saved.networks.value['n1']!;
    network.hostname = 'alpha-host';
    network.flags.acceptDns = true;
    await saved.updateNetwork('n1', network);
    final home = controller(
      backend: FakeBackend(
        collected: () => {
          'n1': instanceInfo(peers: [instancePeer(rx: 1000, tx: 2000)]),
        },
      ),
    );

    await home.refresh();
    await home.checkServiceVersion();

    expect(home.refreshed.value, isTrue);
    expect(home.savedCount.value, 2);
    expect(home.runningCount.value, 1);
    expect(home.runningNames.value, 'alpha');
    expect(home.serviceVersion.value, 1);
    expect(home.address.value, '10.144.0.2');
    expect(home.addressKind.value, AddressKind.virtual);
    expect(
      home.addressSupporting.value,
      allOf(contains('alpha-host.et.net'), contains('alpha')),
    );
    expect(home.addressMoreCount.value, 0);
    expect(
      home.addressTooltip.value,
      allOf(
        contains('10.144.0.2'),
        contains('alpha-host.et.net'),
        contains('alpha'),
      ),
    );
  });

  test(
    'reuses running instance stun_info as cache hit and allows forced re-probe',
    () async {
      var probeCalls = 0;
      final home = controller(
        backend: FakeBackend(
          collected: () => {'n1': instanceInfo(natType: 'Symmetric')},
        ),
        probe: () async {
          probeCalls++;
          return const NatProbe(
            publicAddresses: ['203.0.113.7'],
            natType: NatType.fullCone,
          );
        },
      );

      await home.refresh();
      await home.detectNat();

      expect(home.natType.value, NatType.symmetric);
      expect(probeCalls, 0);

      await home.detectNat(force: true);

      expect(probeCalls, 1);
      expect(home.natType.value, NatType.fullCone);
    },
  );

  test('the STUN probe answers when no instance reports a NAT type', () async {
    final home = controller(backend: FakeBackend(collected: () => const {}));

    await home.refresh();
    await home.detectNat();

    expect(home.natType.value, NatType.portRestricted);
    expect(home.addressKind.value, AddressKind.public);
    expect(home.address.value, '203.0.113.7');
  });

  test('a failed probe records an unknown NAT without an address', () async {
    final home = controller(
      backend: FakeBackend(collected: () => const {}),
      probe: () async => throw StateError('no answer'),
    );

    await home.refresh();
    await home.detectNat();

    expect(home.natType.value, NatType.unknown);
    expect(home.addressKind.value, AddressKind.unavailable);
    expect(home.address.value, isNull);
  });

  test('detectNat is a no-op while a probe is in flight', () async {
    final gate = Completer<void>();
    var calls = 0;
    final home = controller(
      backend: FakeBackend(collected: () => const {}),
      probe: () async {
        calls++;
        await gate.future;
        return const NatProbe();
      },
      service: () async => null,
    );

    final detection = home.detectNat();
    expect(home.probing.value, isTrue);
    await home.detectNat();
    expect(calls, 1);

    gate.complete();
    await detection;
    expect(home.probing.value, isFalse);
  });

  test('measures traffic rates between two refreshes', () async {
    final infos = <String, Map<String, Object?>>{
      'n1': instanceInfo(peers: [instancePeer(rx: 1000, tx: 2000)]),
    };
    final home = controller(backend: FakeBackend(collected: () => infos));

    await home.refresh();
    expect(home.trafficIdle.value, isFalse);
    expect(home.totalReceived.value, 1000);
    expect(home.totalSent.value, 2000);
    expect(home.receiveRate.value, 0, reason: 'the first sample has no rate');
    expect(home.sendRate.value, 0);

    await Future<void>.delayed(const Duration(milliseconds: 20));
    infos['n1'] = instanceInfo(peers: [instancePeer(rx: 3000, tx: 5000)]);
    await home.refresh();
    expect(home.receiveRate.value, greaterThan(0));
    expect(home.sendRate.value, greaterThan(home.receiveRate.value));
    expect(home.totalReceived.value, 3000);

    // A reconnected peer restarts its counters; rates must not go negative.
    infos['n1'] = instanceInfo(peers: [instancePeer(rx: 10, tx: 10)]);
    await home.refresh();
    expect(home.receiveRate.value, 0);
    expect(home.sendRate.value, 0);

    // Nothing running: no traffic at all.
    infos.clear();
    await home.refresh();
    expect(home.trafficIdle.value, isTrue);
    expect(home.totalReceived.value, 0);

    // Rates restart from zero after the last instance stopped.
    infos['n1'] = instanceInfo(peers: [instancePeer(rx: 9000, tx: 9000)]);
    await home.refresh();
    expect(home.receiveRate.value, 0);
    expect(home.totalReceived.value, 9000);
  });

  test('marks refreshed whether or not the collection fails', () async {
    var failing = true;
    final home = controller(
      backend: FakeBackend(
        collected: () =>
            failing ? throw StateError('offline') : {'n1': instanceInfo()},
      ),
    );

    await home.refresh();

    expect(home.refreshed.value, isTrue);
    expect(home.runningCount.value, 0);
    expect(home.trafficIdle.value, isTrue);
    expect(home.addressKind.value, AddressKind.waiting);

    // The failure must not leave the reentrancy guard set.
    failing = false;
    await home.refresh();

    expect(home.runningCount.value, 1);
    expect(home.refreshed.value, isTrue);
  });

  test(
    'a refresh that throws while measuring still releases the guard',
    () async {
      final network = saved.networks.value['n1']!;
      final backend = _ScriptedBackend([
        () async => _ExplodingInstances(),
        () async => {
          'n1': Instance(
            network: network,
            status: InstanceStatus.running,
            events: const [],
            myself: null,
            peers: const [],
          ),
        },
      ]);
      final home = controller(backend: backend);

      await expectLater(home.refresh(), throwsA(isA<StateError>()));

      expect(home.refreshed.value, isTrue, reason: 'the finally must mark it');
      await home.refresh();
      expect(backend.calls, 2, reason: 'a later refresh must still run');
      expect(home.runningCount.value, 1);
    },
  );

  test('disposing during a refresh leaves no stuck guard or error', () async {
    final gate = Completer<void>();
    final backend = _ScriptedBackend([
      () async {
        await gate.future;
        return const <String, Instance>{};
      },
    ]);
    final home = controller(backend: backend);

    final inFlight = home.refresh();
    home.dispose();
    gate.complete();
    await inFlight;

    await home.refresh();
    expect(backend.calls, 1);
  });

  test('a network without a hostname has no Magic DNS host', () async {
    final network = saved.networks.value['n1']!;
    network.flags.acceptDns = true;
    await saved.updateNetwork('n1', network);
    final home = controller(
      backend: FakeBackend(
        // The instance reports a hostname; the network config does not.
        collected: () => {'n1': instanceInfo(hostname: 'alpha-node')},
      ),
    );

    await home.refresh();

    expect(home.addressSupporting.value, 'alpha');
    expect(home.addressTooltip.value, isNull);
  });

  test('a Magic DNS network without a TUN has no Magic DNS host', () async {
    final network = saved.networks.value['n1']!;
    network.hostname = 'alpha-host';
    network.flags.acceptDns = true;
    await saved.updateNetwork('n1', network);
    final home = controller(
      backend: FakeBackend(collected: () => {'n1': instanceInfo()}),
    );

    await home.refresh();
    expect(
      home.addressSupporting.value,
      allOf(contains('alpha-host.et.net'), contains('alpha')),
    );

    // Magic DNS answers on the tunnel's own device: without one, the name
    // cannot resolve and is not shown.
    network.flags.noTun = true;
    await saved.updateNetwork('n1', network);
    await home.refresh();

    expect(home.addressSupporting.value, 'alpha');
    expect(home.addressTooltip.value, isNull);
  });

  test('start refreshes now and when a network is saved', () async {
    final infos = <String, Map<String, Object?>>{'n1': instanceInfo()};
    final home = controller(backend: FakeBackend(collected: () => infos));

    home.setActive(true);
    await pumpEventQueue();

    expect(home.savedCount.value, 2);
    expect(home.runningCount.value, 1);
    expect(home.serviceVersion.value, 1);

    infos['n3'] = instanceInfo();
    await saved.addNetwork('n3', Network()..networkName = 'gamma');
    await pumpEventQueue();

    expect(home.savedCount.value, 3);
    expect(home.runningCount.value, 2);
  });

  test('disposing during a NAT probe writes no disposed signal', () async {
    final gate = Completer<NatProbe>();
    final home = controller(
      backend: FakeBackend(collected: () => const {}),
      probe: () => gate.future,
    );

    final detection = home.detectNat();
    expect(home.probing.value, isTrue);
    home.dispose();
    gate.complete(
      const NatProbe(
        publicAddresses: ['203.0.113.7'],
        natType: NatType.fullCone,
      ),
    );

    await expectLater(detection, completes);
    expect(
      home.probing.peek(),
      isTrue,
      reason: 'the probe result and the flag are not written after dispose',
    );
  });

  test(
    'disposing during the version probe writes no disposed signal',
    () async {
      final gate = Completer<int?>();
      final home = controller(
        backend: FakeBackend(collected: () => const {}),
        service: () => gate.future,
      );

      final check = home.checkServiceVersion();
      home.dispose();
      gate.complete(7);

      await expectLater(check, completes);
      expect(home.serviceVersion.peek(), isNull);
    },
  );

  test('serviceUpgradable is true only in reachable service mode with older version', () async {
    var version = service_meta.serviceVersion - 1;
    final ffiHome = controller(
      backend: FakeBackend(),
      service: () async => version,
    );
    await ffiHome.checkServiceVersion();
    expect(
      ffiHome.serviceUpgradable.value,
      isFalse,
      reason: 'app mode must not offer a service upgrade',
    );

    final serviceBackend = _StatusBackend(
      kind: BackendKind.service,
      status: BackendStatus.ready,
    );
    final serviceHome = controller(
      backend: serviceBackend,
      service: () async => version,
    );
    await serviceHome.checkServiceVersion();
    expect(serviceHome.serviceUpgradable.value, isTrue);

    serviceBackend.statusSignal.value = BackendStatus.unavailable;
    expect(serviceHome.serviceUpgradable.value, isFalse);

    serviceBackend.statusSignal.value = BackendStatus.ready;
    expect(serviceHome.serviceUpgradable.value, isTrue);

    version = service_meta.serviceVersion;
    await serviceHome.checkServiceVersion();
    expect(serviceHome.serviceUpgradable.value, isFalse);
  });

  test('requestServiceUpgrade sets focusServiceSection', () {
    backend_signals.focusServiceSection.value = false;
    addTearDown(() => backend_signals.focusServiceSection.value = false);
    final home = controller(backend: FakeBackend());

    home.requestServiceUpgrade();

    expect(backend_signals.focusServiceSection.value, isTrue);
  });
}

class _StatusBackend extends FakeBackend {
  _StatusBackend({required this.kind, required BackendStatus status})
    : statusSignal = signal(status);

  @override
  final BackendKind kind;

  final Signal<BackendStatus> statusSignal;

  @override
  ReadonlySignal<BackendStatus> get status => statusSignal;
}

/// A backend that answers one queued collection per refresh.
class _ScriptedBackend extends FakeBackend {
  _ScriptedBackend(this.answers);

  final List<Future<Map<String, Instance>> Function()> answers;
  int calls = 0;

  @override
  Future<Map<String, Instance>> collect(Map<String, Network> networks) {
    final answer = answers[calls++];
    return answer();
  }
}

/// A collected instance map whose measuring step throws.
class _ExplodingInstances extends MapBase<String, Instance> {
  final _entries = <String, Instance>{};

  @override
  Iterable<Instance> get values => throw StateError('measuring failed');

  @override
  Instance? operator [](Object? key) => _entries[key];

  @override
  void operator []=(String key, Instance value) => _entries[key] = value;

  @override
  void clear() => _entries.clear();

  @override
  Iterable<String> get keys => _entries.keys;

  @override
  Instance? remove(Object? key) => _entries.remove(key);
}
