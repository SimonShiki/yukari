import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:yukari/controllers/networks/network_instance_controller.dart';
import 'package:yukari/signals/instance_logs.dart';
import 'package:yukari/signals/instances.dart' as running;
import 'package:yukari/signals/networks.dart' as saved;
import 'package:yukari/utils/crypto_utils.dart';
import 'package:yukari_core/models/log_entry.dart';
import 'package:yukari_core/models/models.dart';

import '../fake_backend.dart';
import '../networks_fixture.dart';

void main() {
  const version = '{"time":"2024-01-01T00:00:03Z","event":"ConnectionError"}';
  const peer = '{"time":"2024-01-01T00:00:02Z","event":{"PeerAdded":"2"}}';
  const tun = '{"time":"2024-01-01T00:00:01Z","event":"TunDeviceError"}';
  const listenerPrefix =
      '{"time":"2024-01-01T00:00:00Z","event":{"ListenerAdded":"tcp://0.0.0.0:11010"}}';

  test('refresh collects its own network and records the events', () async {
    await seedNetworks();
    final backend = FakeBackend(collected: () => {'n1': _info});
    final controller = NetworkInstanceController(id: 'n1', backend: backend);
    addTearDown(controller.dispose);

    expect(controller.missing.value, isFalse);
    expect(controller.name.value, 'alpha');
    expect(controller.loaded.value, isFalse);

    await controller.refresh();

    expect(controller.loaded.value, isTrue);
    expect(controller.isRunning.value, isTrue);
    expect(controller.peerCards.value.map((card) => card.hostname), [
      'me',
      'peer-b',
    ]);
    expect(controller.peerCards.value.first.isSelf, isTrue);
    expect(controller.peerCards.value.last.tags, hasLength(2));
    expect(controller.peerCards.value.last.latencyMs, 5);
  });

  test('an unknown network is missing and collects nothing', () async {
    await seedNetworks();
    final backend = FakeBackend(collected: () => {'n1': _info});
    final controller = NetworkInstanceController(id: 'gone', backend: backend);
    addTearDown(controller.dispose);

    await controller.refresh();

    expect(controller.missing.value, isTrue);
    expect(controller.isRunning.value, isFalse);
    expect(controller.peerCards.value, isEmpty);
  });

  test('a failed refresh keeps the last known state', () async {
    await seedNetworks();
    final backend = _FlakyBackend();
    final controller = NetworkInstanceController(id: 'n1', backend: backend);
    addTearDown(controller.dispose);

    await controller.refresh();
    expect(controller.isRunning.value, isTrue);

    backend.fail = true;
    await controller.refresh();

    expect(controller.isRunning.value, isTrue);
    expect(controller.loaded.value, isTrue);
  });

  test('counts and filters the logs', () async {
    await seedNetworks();
    final controller = NetworkInstanceController(id: 'n1');
    addTearDown(controller.dispose);
    seedInstanceLogs('n1', [
      LogEntry.parse(version),
      LogEntry.parse(peer),
      LogEntry.parse(tun),
      LogEntry.parse(listenerPrefix),
    ]);
    addTearDown(() => clearInstanceLogs('n1'));

    expect(controller.count(LogFilter.all).value, 4);
    expect(controller.count(LogFilter.errors).value, 2);
    expect(controller.count(LogFilter.peers).value, 1);
    expect(controller.count(LogFilter.connections).value, 1);
    expect(controller.count(LogFilter.listeners).value, 1);

    expect(controller.visibleLogs.value, hasLength(4));
    controller.selectFilter(LogFilter.errors);
    expect(controller.visibleLogs.value, hasLength(2));
    expect(
      controller.visibleLogs.value.every(
        (entry) => entry.severity == LogSeverity.error,
      ),
      isTrue,
    );
    controller.selectFilter(LogFilter.listeners);
    expect(controller.visibleLogs.value.single.kind, 'ListenerAdded');
  });

  test('selectTab writes the route signal and follows it back', () async {
    await seedNetworks();
    final tab = signal(InstanceTab.logs);
    addTearDown(tab.dispose);
    final controller = NetworkInstanceController(
      id: 'n1',
      initialTab: InstanceTab.peers,
      tab: tab,
      backend: FakeBackend(),
    );
    addTearDown(controller.dispose);

    // The route's tab wins at construction.
    expect(controller.selectedTab.value, InstanceTab.logs);

    controller.selectTab(InstanceTab.peers);

    expect(controller.selectedTab.value, InstanceTab.peers);
    expect(tab.value, InstanceTab.peers);

    tab.value = InstanceTab.logs;

    expect(controller.selectedTab.value, InstanceTab.logs);
  });

  test('a page without a route tab keeps its own selection', () async {
    await seedNetworks();
    final controller = NetworkInstanceController(
      id: 'n1',
      initialTab: InstanceTab.logs,
      backend: FakeBackend(),
    );
    addTearDown(controller.dispose);

    expect(controller.selectedTab.value, InstanceTab.logs);
    controller.selectTab(InstanceTab.peers);
    expect(controller.selectedTab.value, InstanceTab.peers);
  });

  test('entries expand and collapse', () async {
    await seedNetworks();
    final controller = NetworkInstanceController(id: 'n1');
    addTearDown(controller.dispose);
    final entry = LogEntry.parse(peer);

    expect(controller.isExpanded(entry), isFalse);
    controller.toggleExpanded(entry);
    expect(controller.isExpanded(entry), isTrue);
    controller.toggleExpanded(entry);
    expect(controller.isExpanded(entry), isFalse);
  });

  testWidgets(
    'setActive samples single instance on the interval only while active and running',
    (tester) async {
      await tester.runAsync(seedNetworks);
      var runningMap = <String, Map<String, Object?>>{'n1': _info};
      final backend = CountingBackend(collected: () => runningMap);
      final controller = NetworkInstanceController(
        id: 'n1',
        backend: backend,
        refreshInterval: const Duration(seconds: 2),
      );
      addTearDown(controller.dispose);

      controller.setActive(true);
      await tester.pump();
      expect(backend.collectInstanceCalls, 1);
      expect(backend.collects, 0);
      expect(controller.loaded.value, isTrue);

      await tester.pump(const Duration(seconds: 2));
      expect(backend.collectInstanceCalls, 2);

      await tester.pump(const Duration(seconds: 2));
      expect(backend.collectInstanceCalls, 3);

      // Stopping the instance halts the periodic timer immediately.
      runningMap = const {};
      await tester.pump(const Duration(seconds: 2));
      expect(backend.collectInstanceCalls, 4);
      expect(controller.isRunning.value, isFalse);

      await tester.pump(const Duration(seconds: 6));
      expect(backend.collectInstanceCalls, 4);

      controller.setActive(false);
      await tester.pump(const Duration(seconds: 4));
      expect(backend.collectInstanceCalls, 4);
      expect(backend.collects, 0);
    },
  );

  test('disposing during a refresh writes no disposed signal', () async {
    await seedNetworks();
    final backend = _GatedBackend();
    final controller = NetworkInstanceController(id: 'n1', backend: backend);
    addTearDown(controller.dispose);

    final refreshing = controller.refresh();
    controller.dispose();
    backend.gate.complete();

    await expectLater(refreshing, completes);
    // The collection lands in the shared store, which outlives the pane.
    expect(running.instances.value.keys, ['n1']);
    expect(running.instancesLoaded.disposed, isFalse);
    expect(running.instances.disposed, isFalse);
  });

  group('managed credentials', () {
    final fixedNow = DateTime.utc(2026, 12, 23, 12, 0);
    final nowUnix = fixedNow.millisecondsSinceEpoch ~/ 1000;

    Map<String, Object?> infoWithPeerKeys({
      required String matchedPubKey,
      String? unmatchedPubKey,
    }) => {
      'running': true,
      'my_node_info': {
        'peer_id': 1,
        'hostname': 'me',
        'version': '2.7.0',
        'stun_info': {'udp_nat_type': 'FullCone'},
        'virtual_ipv4': {
          'address': {'addr': (10 << 24) | (144 << 16) | 1},
        },
      },
      'peer_route_pairs': [
        {
          'route': {
            'peer_id': 2,
            'hostname': 'guest-online',
            'next_hop_peer_id': 2,
          },
          'peer': {
            'conns': [
              {
                'peer_identity_type': 'Credential',
                'secure_auth_level': 'PeerVerified',
                'noise_remote_static_pubkey': matchedPubKey,
                'tunnel': {'tunnel_type': 'tcp'},
                'stats': {'latency_us': '5000'},
              },
            ],
          },
        },
        if (unmatchedPubKey != null)
          {
            'route': {
              'peer_id': 3,
              'hostname': 'guest-relayed',
              'next_hop_peer_id': 9,
            },
            'peer': {
              'conns': [
                {
                  'peer_identity_type': 'Credential',
                  'secure_auth_level': 'PeerVerified',
                  'noise_remote_static_pubkey': unmatchedPubKey,
                  'tunnel': {'tunnel_type': 'tcp'},
                },
              ],
            },
          },
      ],
    };

    test(
      'matches online peer by derived public key and lists unmatched ones',
      () async {
        final onlineSecret = base64.encode(List<int>.filled(32, 11));
        final onlinePub = await derivePublicKey(onlineSecret);
        final pendingSecret = base64.encode(List<int>.filled(32, 22));
        final expiredSecret = base64.encode(List<int>.filled(32, 33));
        final otherPub = base64.encode(List<int>.filled(32, 44));

        await seedWith({
          'n1': Network()
            ..networkName = 'mesh'
            ..managedCredentials = [
              ManagedCredential(
                id: 'guest-1',
                secret: onlineSecret,
                expiryUnix: nowUnix + 2 * 3600 + 15 * 60,
                groups: ['guest'],
                allowRelay: true,
                allowedProxyCidrs: ['192.168.1.0/24'],
                reusable: false,
              ),
              ManagedCredential(
                id: 'guest-pending',
                secret: pendingSecret,
                expiryUnix: nowUnix + 3600,
              ),
              ManagedCredential(
                id: 'guest-expired',
                secret: expiredSecret,
                expiryUnix: nowUnix - 600,
              ),
            ],
        });

        final backend = FakeBackend(
          collected: () => {
            'n1': infoWithPeerKeys(
              matchedPubKey: onlinePub,
              unmatchedPubKey: otherPub,
            ),
          },
        );
        final controller = NetworkInstanceController(
          id: 'n1',
          backend: backend,
          clock: () => fixedNow,
        );
        addTearDown(controller.dispose);

        await controller.refresh();
        await pumpEventQueue();

        final cards = controller.peerCards.value;
        expect(cards, hasLength(3));
        final matched = cards[1];
        expect(matched.lease, isNotNull);
        expect(matched.lease!.credentialId, 'guest-1');
        expect(matched.lease!.groups, ['guest']);
        expect(matched.lease!.allowRelay, isTrue);
        expect(matched.lease!.allowedProxyCidrs, ['192.168.1.0/24']);
        expect(matched.lease!.reusable, isFalse);
        expect(matched.tags.first.label, contains('guest-1'));
        expect(matched.tags.first.label, contains('2h15m'));

        final relayed = cards[2];
        expect(relayed.lease, isNull);
        expect(relayed.tags, isNotEmpty);
        expect(relayed.tags.first.label, isNotEmpty);
        expect(relayed.tags.first.label, isNot(contains('guest-1')));

        expect(controller.unmatchedCredentials.value.map((c) => c.id), [
          'guest-pending',
          'guest-expired',
        ]);
      },
    );

    test('renew, update, and revoke persist and hot-patch config', () async {
      final onlineSecret = base64.encode(List<int>.filled(32, 51));
      final onlinePub = await derivePublicKey(onlineSecret);
      final expiredSecret = base64.encode(List<int>.filled(32, 52));
      final activeExpiry = nowUnix + 3600;
      final expiredExpiry = nowUnix - 1800;

      await seedWith({
        'n1': Network()
          ..networkName = 'mesh'
          ..managedCredentials = [
            ManagedCredential(
              id: 'active-1',
              secret: onlineSecret,
              expiryUnix: activeExpiry,
            ),
            ManagedCredential(
              id: 'expired-1',
              secret: expiredSecret,
              expiryUnix: expiredExpiry,
            ),
          ],
      });

      final backend = FakeBackend(
        collected: () => {'n1': infoWithPeerKeys(matchedPubKey: onlinePub)},
      );
      final controller = NetworkInstanceController(
        id: 'n1',
        backend: backend,
        clock: () => fixedNow,
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      await pumpEventQueue();

      // Renew active extends from existing expiry.
      expect(
        await controller.renewCredential('active-1', const Duration(hours: 2)),
        isTrue,
      );
      expect(
        (await persisted('n1')).managedCredentials
            .firstWhere((c) => c.id == 'active-1')
            .expiryUnix,
        activeExpiry + 7200,
      );

      // Renew expired extends from now.
      expect(
        await controller.renewCredential('expired-1', const Duration(hours: 1)),
        isTrue,
      );
      expect(
        (await persisted('n1')).managedCredentials
            .firstWhere((c) => c.id == 'expired-1')
            .expiryUnix,
        nowUnix + 3600,
      );

      // Invalid CIDR is rejected without patching.
      final patchCount = backend.patched.length;
      final bad = controller.credentialById('active-1')!
        ..allowedProxyCidrs = ['not-a-cidr'];
      expect(await controller.updateCredential(bad), isFalse);
      expect(backend.patched, hasLength(patchCount));

      // Valid update normalizes and patches.
      final good = controller.credentialById('active-1')!
        ..groups = [' guest ', 'guest', 'ops']
        ..allowedProxyCidrs = [' 10.0.0.0/24 ', '10.0.0.0/24']
        ..allowRelay = true
        ..reusable = false;
      expect(await controller.updateCredential(good), isTrue);
      final updated = (await persisted('n1')).managedCredentials
          .firstWhere((c) => c.id == 'active-1');
      expect(updated.groups, ['guest', 'ops']);
      expect(updated.allowedProxyCidrs, ['10.0.0.0/24']);
      expect(updated.allowRelay, isTrue);
      expect(updated.reusable, isFalse);
      expect(backend.patched.last.patch, contains('managed_credentials'));

      // Revoke removes credential and patches.
      expect(await controller.revokeCredential('expired-1'), isTrue);
      expect((await persisted('n1')).managedCredentials.map((c) => c.id), [
        'active-1',
      ]);
    });

    test(
      'patch failure rolls back persisted credential and shows message',
      () async {
        final secret = base64.encode(List<int>.filled(32, 61));
        final pub = await derivePublicKey(secret);
        final messages = <String>[];

        await seedWith({
          'n1': Network()
            ..networkName = 'mesh'
            ..managedCredentials = [
              ManagedCredential(
                id: 'c1',
                secret: secret,
                expiryUnix: nowUnix + 3600,
              ),
            ],
        });

        final backend = FakeBackend(
          collected: () => {'n1': infoWithPeerKeys(matchedPubKey: pub)},
        )..patchError = StateError('rpc failed');

        final controller = NetworkInstanceController(
          id: 'n1',
          backend: backend,
          clock: () => fixedNow,
          showMessage: messages.add,
        );
        addTearDown(controller.dispose);
        await controller.refresh();
        await pumpEventQueue();

        expect(await controller.revokeCredential('c1'), isFalse);
        expect((await persisted('n1')).managedCredentials.map((c) => c.id), [
          'c1',
        ]);
        expect(messages, hasLength(1));
        expect(messages.single, contains('rpc failed'));
      },
    );

    test('unrelated network edit preserves matched credentials', () async {
      final secret = base64.encode(List<int>.filled(32, 71));
      final pub = await derivePublicKey(secret);

      await seedWith({
        'n1': Network()
          ..networkName = 'mesh'
          ..managedCredentials = [
            ManagedCredential(
              id: 'c1',
              secret: secret,
              expiryUnix: nowUnix + 3600,
            ),
          ],
      });

      final backend = FakeBackend(
        collected: () => {'n1': infoWithPeerKeys(matchedPubKey: pub)},
      );
      final controller = NetworkInstanceController(
        id: 'n1',
        backend: backend,
        clock: () => fixedNow,
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      await pumpEventQueue();

      final initialLease = controller.peerCards.value[1].lease;
      expect(initialLease, isNotNull);

      final edited = saved.networks.peek()['n1']!.copy()
        ..networkName = 'mesh-renamed';
      await saved.updateNetwork('n1', edited);
      await pumpEventQueue();

      expect(controller.name.value, 'mesh-renamed');
      expect(controller.peerCards.value[1].lease?.credentialId, 'c1');
    });
  });
}

/// A backend whose collection waits for the test to release it.
class _GatedBackend extends FakeBackend {
  _GatedBackend() : super(collected: () => {'n1': _info});

  final gate = Completer<void>();

  @override
  Future<Map<String, Object?>?> collectInstanceInfo(String id) async {
    await gate.future;
    return super.collectInstanceInfo(id);
  }
}

/// The EasyTier information of one running instance with one peer.
final Map<String, Object?> _info = {
  'running': true,
  'my_node_info': {
    'peer_id': 1,
    'hostname': 'me',
    'version': '2.7.0',
    'stun_info': {'udp_nat_type': 'FullCone'},
    'virtual_ipv4': {
      'address': {'addr': (10 << 24) | (144 << 16) | 1},
    },
  },
  'peer_route_pairs': [
    {
      'route': {
        'peer_id': 2,
        'hostname': 'peer-b',
        'next_hop_peer_id': 2,
        'ipv4_addr': {
          'address': {'addr': (10 << 24) | (144 << 16) | 2},
        },
        'stun_info': {'udp_nat_type': 'PortRestricted'},
      },
      'peer': {
        'conns': [
          {
            'peer_identity_type': 'Credential',
            'secure_auth_level': 'PeerVerified',
            'tunnel': {'tunnel_type': 'tcp'},
            'stats': {
              'latency_us': '5000',
              'rx_bytes': '1',
              'tx_bytes': '2',
              'rx_packets': '3',
              'tx_packets': '4',
            },
          },
        ],
      },
    },
  ],
};

/// A backend that can start failing.
class _FlakyBackend extends FakeBackend {
  _FlakyBackend() : super(collected: () => {'n1': _info});

  bool fail = false;

  @override
  Future<Map<String, Object?>?> collectInstanceInfo(String id) async {
    if (fail) throw Exception('lost');
    return super.collectInstanceInfo(id);
  }
}
