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
