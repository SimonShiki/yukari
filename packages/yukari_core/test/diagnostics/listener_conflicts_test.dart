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

    test('detects localhost/IPv4-mapped conflicts, trailing dot DNS, and redacts source URIs', () {
      final a = Network()
        ..networkName = 'alpha'
        ..socks5Proxy = Uri.parse('socks5://user:pass@localhost:11010')
        ..listeners = ['tcp://host.local.:11011'];
      final b = Network()
        ..networkName = 'beta'
        ..listeners = [
          'tcp://[::ffff:127.0.0.1]:11010',
          'tcp://host.local:11011',
        ];

      final conflicts = auditAllPortConflicts({'a': a, 'b': b});
      expect(conflicts, hasLength(2));
      expect(conflicts.every((c) => !c.source.contains('pass')), isTrue);
      expect(conflicts.any((c) => c.source.contains('***')), isTrue);
    });
  });
}
