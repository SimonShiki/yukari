import 'package:test/test.dart';
import 'package:yukari_core/diagnostics/listener_conflicts.dart';
import 'package:yukari_core/diagnostics/network_conflicts.dart';
import 'package:yukari_core/models/models.dart';

void main() {
  group('defaultListeners', () {
    test('picks tcp and udp 11010 on 0.0.0.0 when no networks exist', () {
      expect(defaultListeners(const []).map((u) => u.toString()), [
        'tcp://0.0.0.0:11010',
        'udp://0.0.0.0:11010',
      ]);
    });

    test('skips to 11011 when either tcp or udp 11010 is taken', () {
      final onlyTcp = Network()..listeners = ['tcp://0.0.0.0:11010'];
      final onlyUdp = Network()..listeners = ['udp://0.0.0.0:11010'];
      expect(defaultListeners([onlyTcp]).map((u) => u.toString()), [
        'tcp://0.0.0.0:11011',
        'udp://0.0.0.0:11011',
      ]);
      expect(defaultListeners([onlyUdp]).map((u) => u.toString()), [
        'tcp://0.0.0.0:11011',
        'udp://0.0.0.0:11011',
      ]);
    });

    test('skips ports used by ws/wss/quic/wg and other local bindings', () {
      final wsNet = Network()..listeners = ['ws://127.0.0.1:11010'];
      final quicNet = Network()
        ..flags = (NetworkFlags()..quicListenPort = 11011);
      final vpnEnabled = Network()
        ..vpnPortal = VpnPortal(
          enabled: true,
          wireguardListen: '0.0.0.0:11012',
        );
      final vpnDisabled = Network()
        ..vpnPortal = VpnPortal(
          enabled: false,
          wireguardListen: '0.0.0.0:11013',
        );
      final socksNet = Network()
        ..socks5Proxy = Uri.parse('socks5://127.0.0.1:11013');
      final forwardNet = Network()
        ..portForwards = [
          PortForward(
            protocol: 'udp',
            bindAddress: '0.0.0.0:11014',
            destinationAddress: '10.126.126.2:11014',
          ),
        ];

      // 11010 (ws), 11011 (quic), 11012 (enabled vpnPortal), 11013 (socks5), 11014 (forward)
      expect(
        defaultListeners([
          wsNet,
          quicNet,
          vpnEnabled,
          vpnDisabled,
          socksNet,
          forwardNet,
        ]).map((u) => u.toString()),
        ['tcp://0.0.0.0:11015', 'udp://0.0.0.0:11015'],
      );

      // Disabled vpnPortal alone does not block 11010.
      expect(defaultListeners([vpnDisabled]).map((u) => u.toString()), [
        'tcp://0.0.0.0:11010',
        'udp://0.0.0.0:11010',
      ]);
    });
  });

  group('findListenerConflict', () {
    test('detects same-network and other-network conflicts', () {
      final current = Network()
        ..networkName = 'alpha'
        ..listeners = ['tcp://0.0.0.0:11010'];
      final other = Network()
        ..networkName = 'beta'
        ..listeners = ['udp://0.0.0.0:11011'];

      final selfConflict = findListenerConflict(
        'ws://127.0.0.1:11010',
        currentNetwork: current,
        otherNetworks: [other],
      );
      expect(selfConflict, isNotNull);
      expect(selfConflict!.networkName, isNull);

      final otherConflict = findListenerConflict(
        'quic://192.168.1.10:11011',
        currentNetwork: current,
        otherNetworks: [other],
      );
      expect(otherConflict, isNotNull);
      expect(otherConflict!.networkName, 'beta');
    });

    test('distinguishes tcp family from udp family and specific hosts', () {
      final other = Network()
        ..networkName = 'beta'
        ..listeners = ['tcp://127.0.0.1:11010', 'tcp://[::]:11012'];

      // Different transport family (UDP vs TCP) on same port/host does not conflict.
      expect(
        findListenerConflict(
          'udp://127.0.0.1:11010',
          currentNetwork: null,
          otherNetworks: [other],
        ),
        isNull,
      );

      // Different specific IPv4 addresses on same port/family do not conflict.
      expect(
        findListenerConflict(
          'tcp://192.168.1.2:11010',
          currentNetwork: null,
          otherNetworks: [other],
        ),
        isNull,
      );

      // IPv6 wildcard [::] conflicts with IPv4 host on same port/family.
      expect(
        findListenerConflict(
          'tcp://127.0.0.1:11012',
          currentNetwork: null,
          otherNetworks: [other],
        )?.networkName,
        'beta',
      );
    });

    test('ignores port 0 listeners for conflict checks', () {
      final current = Network()
        ..networkName = 'alpha'
        ..listeners = ['tcp://0.0.0.0:0'];
      final other = Network()
        ..networkName = 'beta'
        ..listeners = ['tcp://0.0.0.0:0'];

      expect(
        findListenerConflict(
          'tcp://0.0.0.0:0',
          currentNetwork: current,
          otherNetworks: [other],
        ),
        isNull,
      );
    });

    test('replacing excludes only one matching listener occurrence', () {
      const target = 'tcp://0.0.0.0:11010';
      final single = Network()..listeners = [target];
      expect(
        findListenerConflict(
          target,
          currentNetwork: single,
          otherNetworks: const [],
          replacing: target,
        ),
        isNull,
      );

      final duplicated = Network()..listeners = [target, target];
      final conflict = findListenerConflict(
        target,
        currentNetwork: duplicated,
        otherNetworks: const [],
        replacing: target,
      );
      expect(conflict, isNotNull);
      expect(conflict!.networkName, isNull);
    });
  });

  group('auditNetworkPortConflicts', () {
    test(
      'detects self-conflicts and cross-network conflicts across sources',
      () {
        final a = Network()
          ..networkName = 'alpha'
          ..listeners = ['tcp://0.0.0.0:11010', 'ws://127.0.0.1:11010']
          ..flags = (NetworkFlags()..quicListenPort = 11012);
        final b = Network()
          ..networkName = 'beta'
          ..vpnPortal = VpnPortal(
            enabled: true,
            wireguardListen: '0.0.0.0:11012',
          );

        final conflicts = auditNetworkPortConflicts(
          a,
          networkId: 'id-a',
          otherNetworks: {'id-a': a, 'id-b': b},
        );

        expect(conflicts, hasLength(2));
        expect(conflicts.where((c) => c.isSelfConflict), hasLength(1));
        expect(
          conflicts.where((c) => c.conflictWithNetworkId == 'id-b'),
          hasLength(1),
        );
      },
    );

    test('ignores ephemeral port 0 listeners for conflict detection', () {
      final a = Network()
        ..networkName = 'alpha'
        ..listeners = ['tcp://0.0.0.0:0', 'tcp://0.0.0.0:0'];
      final b = Network()
        ..networkName = 'beta'
        ..listeners = ['tcp://0.0.0.0:0'];

      expect(
        auditNetworkPortConflicts(
          a,
          networkId: 'id-a',
          otherNetworks: {'id-a': a, 'id-b': b},
        ),
        isEmpty,
      );
    });

    test(
      'auditAllPortConflicts deduplicates symmetric cross-network pairs',
      () {
        final a = Network()
          ..networkName = 'alpha'
          ..listeners = ['tcp://0.0.0.0:11010'];
        final b = Network()
          ..networkName = 'beta'
          ..socks5Proxy = Uri.parse('socks5://127.0.0.1:11010');

        final conflicts = auditAllPortConflicts({'a': a, 'b': b});
        expect(conflicts, hasLength(1));
        expect(conflicts.single.networkId, 'a');
        expect(conflicts.single.conflictWithNetworkId, 'b');
      },
    );

    test('detects localhost/IPv4-mapped conflicts and trailing dot DNS', () {
      final a = Network()
        ..networkName = 'alpha'
        ..socks5Proxy = Uri.parse('socks5://localhost:11010')
        ..listeners = ['tcp://host.local.:11011'];
      final b = Network()
        ..networkName = 'beta'
        ..listeners = [
          'tcp://[::ffff:127.0.0.1]:11010',
          'tcp://host.local:11011',
        ];

      final conflicts = auditAllPortConflicts({'a': a, 'b': b});
      expect(conflicts, hasLength(2));
    });

    test('auditAllPortConflicts preserves order across 3 networks', () {
      Network net(String name, List<String> listeners, [String? socks5]) =>
          Network(
            networkName: name,
            listeners: listeners,
            socks5Proxy: socks5 == null ? null : Uri.parse(socks5),
          );
      final a = net('alpha', [
        'tcp://0.0.0.0:11010',
        'ws://127.0.0.1:11010',
        'udp://0.0.0.0:11020',
      ]);
      final b = net('beta', [
        'tcp://127.0.0.1:11010',
        'tcp://0.0.0.0:11030',
      ], 'socks5://127.0.0.1:11030');
      final c = net('gamma', [
        'udp://127.0.0.1:11020',
        'tcp://127.0.0.1:11030',
      ]);
      expect(
        [
          for (final i in auditAllPortConflicts({'a': a, 'b': b, 'c': c}))
            '${i.networkId}->${i.conflictWithNetworkId}:${i.binding}',
        ],
        [
          'a->a:tcp://0.0.0.0:11010',
          'a->b:tcp://0.0.0.0:11010',
          'a->b:tcp://127.0.0.1:11010',
          'a->c:udp://0.0.0.0:11020',
          'b->b:tcp://0.0.0.0:11030',
          'b->c:tcp://0.0.0.0:11030',
          'b->c:tcp://127.0.0.1:11030',
        ],
      );
    });
  });
}
