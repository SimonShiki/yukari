import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yukari/backend/android_backend.dart';
import 'package:yukari/backend/android_vpn.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/system/magic_dns.dart';

Network _network({
  String name = 'alpha',
  bool acceptDns = true,
  bool noTun = false,
  String? ipv4,
  String? ipv6,
  int mtu = 1380,
}) => Network()
  ..networkName = name
  ..ipv4 = ipv4
  ..ipv6 = ipv6
  ..flags = (NetworkFlags()
    ..acceptDns = acceptDns
    ..noTun = noTun
    ..mtu = mtu);

typedef _VpnStartCall = ({
  String networkName,
  List<String> addresses,
  int mtu,
  List<String> routes,
  String? dns,
  String appProxyMode,
  List<String> appProxyPackages,
});

/// A VPN whose calls are recorded; [record] is what an [AndroidBackend] drives.
class _RecordingVpn {
  _RecordingVpn({this.nextFd = 7});

  int nextFd;
  Object? startError;
  final failingNames = <String>{};
  Object? stopError;
  final started = <_VpnStartCall>[];
  var stops = 0;
  var permissions = 0;

  AndroidVpn get record => (
    start:
        ({
          required String networkName,
          required List<String> addresses,
          required int mtu,
          required List<String> routes,
          String? dns,
          String appProxyMode = 'all',
          List<String> appProxyPackages = const [],
        }) async {
          started.add((
            networkName: networkName,
            addresses: addresses,
            mtu: mtu,
            routes: routes,
            dns: dns,
            appProxyMode: appProxyMode,
            appProxyPackages: appProxyPackages,
          ));
          if (startError case final error?) throw error;
          if (failingNames.contains(networkName)) {
            throw StateError('configured VPN failure');
          }
          return nextFd++;
        },
    stop: () async {
      stops++;
      if (stopError case final error?) throw error;
    },
    requestPermission: () async {
      permissions++;
      return false;
    },
  );
}

class _FakeTunMember {
  const _FakeTunMember({
    this.addresses = const [],
    this.routes = const [],
    this.dns,
    this.rejectedError,
  });

  final List<String> addresses;
  final List<String> routes;
  final String? dns;
  final String? rejectedError;
}

/// An [AndroidBackend] whose EasyTier side is recorded instead of run.
class _TestAndroidBackend extends AndroidBackend {
  _TestAndroidBackend(AndroidVpn vpn, {super.onRevoked, super.appProxy})
    : super(vpn: vpn);

  final ran = <String>[];
  final patched = <(String id, Map<String, Object?> patch)>[];
  final deleted = <String>[];
  final attachCalls = <(int fd, String ids)>[];
  final tunSpecs = <String, _FakeTunMember>{};
  final attachRejections = <String, String>{};
  Map<String, Map<String, Object?>> collected = const {};
  int? failNextAttachFd;
  Future<void> Function()? beforeDelete;

  @override
  Future<void> runInstance(String config) async => ran.add(config);

  @override
  Future<void> patchInstanceConfig(
    String id,
    Map<String, Object?> patch,
  ) async => patched.add((id, patch));

  @override
  Future<void> deleteInstances(List<String> ids) async {
    await beforeDelete?.call();
    deleted.addAll(ids);
  }

  @override
  Future<void> stopAllInstances() async {}

  @override
  Future<Map<String, Map<String, Object?>>> readNetworkInfos() async =>
      collected;

  @override
  Future<MobileTunConfig> getMobileTunConfig(List<String> ids) async =>
      _buildConfig(ids);

  @override
  Future<MobileTunConfig> attachMobileTunFd(
    int fd, [
    List<String> ids = const [],
  ]) async {
    attachCalls.add((fd, ids.join(',')));
    if (fd <= 0) return const MobileTunConfig();
    if (fd == failNextAttachFd) {
      failNextAttachFd = null;
      throw StateError('TUN attach failed');
    }
    return _buildConfig(ids, extraRejections: attachRejections);
  }

  MobileTunConfig _buildConfig(
    List<String> ids, {
    Map<String, String> extraRejections = const {},
  }) {
    final accepted = <String>[];
    final addresses = <String>{};
    final routes = <String>{};
    String? dns;
    final rejected = <MobileTunMemberError>[];

    for (final id in ids) {
      final spec = tunSpecs[id];
      if (spec == null) continue;
      if (spec.rejectedError case final error?) {
        rejected.add(MobileTunMemberError(instanceName: id, error: error));
        continue;
      }
      if (extraRejections[id] case final error?) {
        rejected.add(MobileTunMemberError(instanceName: id, error: error));
        continue;
      }
      accepted.add(id);
      addresses.addAll(spec.addresses);
      routes.addAll(spec.routes);
      if (spec.dns != null) dns = spec.dns;
    }

    return MobileTunConfig(
      instanceNames: accepted,
      addresses: addresses.toList()..sort(),
      routes: routes.toList()..sort(),
      dns: dns,
      rejected: rejected,
    );
  }
}

void main() {
  group('buildAndroidVpnConfig', () {
    test(
      'projects network names, min MTU, sorted addresses/routes, and appProxy',
      () {
        final config = buildAndroidVpnConfig(
          const MobileTunConfig(
            instanceNames: ['n1', 'n2', 'unknown'],
            addresses: ['10.2.0.2/24', '10.1.0.2/24', 'fd00:2::2/64'],
            routes: ['10.2.0.0/24', '100.100.100.101/32', '10.1.0.0/24'],
            dns: magicDnsServer,
          ),
          {
            'n1': _network(name: 'alpha', mtu: 1420),
            'n2': _network(name: 'beta', mtu: 1300),
          },
          appProxy: AppProxyConfig.normalized(
            mode: AppProxyMode.allow,
            allowPackages: ['com.example.app'],
          ),
        );

        expect(config.networkNames, ['alpha', 'beta']);
        expect(config.addresses, [
          '10.1.0.2/24',
          '10.2.0.2/24',
          'fd00:2::2/64',
        ]);
        expect(config.routes, [
          '10.1.0.0/24',
          '10.2.0.0/24',
          '100.100.100.101/32',
        ]);
        expect(config.mtu, 1300);
        expect(config.dns, magicDnsServer);
        expect(config.appProxyMode, AppProxyMode.allow);
        expect(config.appProxyPackages, ['com.example.app']);
      },
    );

    test('defaults MTU to 1420 when no members match', () {
      final config = buildAndroidVpnConfig(
        const MobileTunConfig(addresses: ['10.1.0.1/24']),
        const {},
      );
      expect(config.mtu, 1420);
      expect(config.networkNames, isEmpty);
    });

    test(
      'operator == includes networkNames while sameTunnelConfigAs ignores them',
      () {
        const a = AndroidVpnConfig(
          networkNames: ['alpha'],
          addresses: ['10.1.0.1/24'],
          mtu: 1420,
          routes: ['10.1.0.0/24'],
        );
        const b = AndroidVpnConfig(
          networkNames: ['beta'],
          addresses: ['10.1.0.1/24'],
          mtu: 1420,
          routes: ['10.1.0.0/24'],
        );
        expect(a == b, isFalse);
        expect(a.sameTunnelConfigAs(b), isTrue);
      },
    );
  });

  group('AndroidBackend', () {
    test('a TUN network takes the VPN and hands over its fd', () async {
      final vpn = _RecordingVpn(nextFd: 9);
      final backend = _TestAndroidBackend(vpn.record)
        ..tunSpecs['n1'] = const _FakeTunMember(
          addresses: ['10.126.126.2/24'],
          routes: ['10.126.126.0/24', '100.100.100.101/32'],
          dns: magicDnsServer,
        );
      addTearDown(backend.dispose);

      await backend.start('n1', _network(ipv4: '10.126.126.2/24'));

      expect(vpn.started.single.networkName, 'alpha');
      expect(vpn.started.single.addresses, ['10.126.126.2/24']);
      expect(vpn.started.single.routes, [
        '10.126.126.0/24',
        '100.100.100.101/32',
      ]);
      expect(vpn.started.single.dns, magicDnsServer);
      expect(backend.attachCalls, [(9, 'n1')]);
    });

    test('two disjoint TUN networks share one rebuilt VPN', () async {
      final vpn = _RecordingVpn(nextFd: 9);
      final backend = _TestAndroidBackend(vpn.record)
        ..tunSpecs['n1'] = const _FakeTunMember(
          addresses: ['10.1.0.1/24'],
          routes: ['10.1.0.0/24', '100.100.100.101/32'],
          dns: magicDnsServer,
        )
        ..tunSpecs['n2'] = const _FakeTunMember(
          addresses: ['10.2.0.1/24'],
          routes: ['10.2.0.0/24', '100.100.100.101/32'],
          dns: magicDnsServer,
        );
      addTearDown(backend.dispose);

      await backend.start('n1', _network(name: 'alpha', ipv4: '10.1.0.1/24'));
      await backend.start('n2', _network(name: 'beta', ipv4: '10.2.0.1/24'));

      expect(vpn.started, hasLength(2));
      expect(vpn.started.last.addresses, ['10.1.0.1/24', '10.2.0.1/24']);
      expect(vpn.started.last.routes, [
        '10.1.0.0/24',
        '10.2.0.0/24',
        '100.100.100.101/32',
      ]);
      // Awaited detach (0, '') before rebuilding, then single attach (10, 'n1,n2').
      expect(backend.attachCalls, [(9, 'n1'), (0, ''), (10, 'n1,n2')]);
      expect(vpn.stops, 0);
    });

    test(
      'stopping one of two TUN networks rebuilds for the remaining one',
      () async {
        final vpn = _RecordingVpn(nextFd: 9);
        final backend = _TestAndroidBackend(vpn.record)
          ..tunSpecs['n1'] = const _FakeTunMember(
            addresses: ['10.1.0.1/24'],
            routes: ['10.1.0.0/24'],
          )
          ..tunSpecs['n2'] = const _FakeTunMember(
            addresses: ['10.2.0.1/24'],
            routes: ['10.2.0.0/24'],
          );
        addTearDown(backend.dispose);

        await backend.start('n1', _network(name: 'alpha', ipv4: '10.1.0.1/24'));
        await backend.start('n2', _network(name: 'beta', ipv4: '10.2.0.1/24'));
        backend.attachCalls.clear();

        await backend.stop(['n1']);

        expect(vpn.stops, 0, reason: 'beta still uses the shared VPN');
        expect(vpn.started.last.networkName, 'beta');
        expect(vpn.started.last.addresses, ['10.2.0.1/24']);
        expect(backend.attachCalls, [(0, ''), (11, 'n2')]);

        await backend.stop(['n2']);
        expect(vpn.stops, 1, reason: 'last TUN network tears down the VPN');
      },
    );

    test('rejects a conflicting second network from getMobileTunConfig without dropping the first', () async {
      final vpn = _RecordingVpn(nextFd: 9);
      final backend = _TestAndroidBackend(vpn.record)
        ..tunSpecs['n1'] = const _FakeTunMember(
          addresses: ['10.1.0.1/24'],
          routes: ['10.1.0.0/24'],
        )
        ..tunSpecs['n2'] = const _FakeTunMember(
          rejectedError: 'route overlaps member n1',
        );
      addTearDown(backend.dispose);

      await backend.start('n1', _network(name: 'alpha'));

      await expectLater(
        backend.start('n2', _network(name: 'beta')),
        throwsStateError,
      );
      expect(vpn.started, hasLength(1));
      expect(vpn.stops, 0);
      expect(backend.deleted, ['n2']);
      expect(backend.attachCalls, [(9, 'n1')]);
    });

    test('rejects a conflicting second network during attachMobileTunFd and rolls back', () async {
      final vpn = _RecordingVpn(nextFd: 9);
      final backend = _TestAndroidBackend(vpn.record)
        ..tunSpecs['n1'] = const _FakeTunMember(
          addresses: ['10.1.0.1/24'],
          routes: ['10.1.0.0/24'],
        )
        ..tunSpecs['n2'] = const _FakeTunMember(
          addresses: ['10.2.0.1/24'],
          routes: ['10.2.0.0/24'],
        )
        ..attachRejections['n2'] = 'route conflict on attach';
      addTearDown(backend.dispose);

      await backend.start('n1', _network(name: 'alpha', ipv4: '10.1.0.1/24'));
      await expectLater(
        backend.start('n2', _network(name: 'beta', ipv4: '10.2.0.1/24')),
        throwsStateError,
      );

      expect(backend.deleted, ['n2']);
      expect(vpn.started, hasLength(3));
      expect(vpn.started.last.networkName, 'alpha');
      expect(vpn.stops, 0);
      expect(backend.attachCalls.last, (11, 'n1'));
    });

    test('a no-TUN network never touches the VPN', () async {
      final vpn = _RecordingVpn();
      final backend = _TestAndroidBackend(vpn.record);
      addTearDown(backend.dispose);

      await backend.start('n1', _network(noTun: true));

      expect(vpn.started, isEmpty);
      expect(backend.ran, hasLength(1));
    });

    test('stopping a no-TUN network leaves the running VPN up', () async {
      final vpn = _RecordingVpn();
      final backend = _TestAndroidBackend(vpn.record)
        ..tunSpecs['n1'] = const _FakeTunMember(
          addresses: ['10.1.0.1/24'],
          routes: ['10.1.0.0/24'],
        );
      addTearDown(backend.dispose);
      await backend.start('n1', _network());
      await backend.start('n2', _network(name: 'beta', noTun: true));

      await backend.stop(['n2']);
      expect(vpn.stops, 0, reason: 'the TUN network still owns the VPN');

      await backend.stop(['n1']);
      expect(vpn.stops, 1, reason: 'its owner stopped the VPN');
    });

    test('a failed start stops the instance and the VPN service', () async {
      final vpn = _RecordingVpn()..startError = StateError('Bad address');
      final backend = _TestAndroidBackend(vpn.record)
        ..tunSpecs['n1'] = const _FakeTunMember(
          addresses: ['10.1.0.1/24'],
          routes: ['10.1.0.0/24'],
        );
      addTearDown(backend.dispose);

      await expectLater(backend.start('n1', _network()), throwsStateError);

      expect(backend.deleted, ['n1']);
      expect(vpn.stops, 1, reason: 'a failed start leaves no VPN behind');
    });

    test(
      'a failed second start restores the surviving network\'s fd',
      () async {
        final vpn = _RecordingVpn(nextFd: 9);
        final backend = _TestAndroidBackend(vpn.record)
          ..tunSpecs['n1'] = const _FakeTunMember(
            addresses: ['10.1.0.1/24'],
            routes: ['10.1.0.0/24'],
          )
          ..tunSpecs['n2'] = const _FakeTunMember(
            addresses: ['10.2.0.1/24'],
            routes: ['10.2.0.0/24'],
          );
        addTearDown(backend.dispose);
        await backend.start('n1', _network(name: 'alpha', ipv4: '10.1.0.1/24'));
        vpn.startError = StateError('Bad address');
        backend.attachCalls.clear();

        await expectLater(
          backend.start('n2', _network(name: 'beta', ipv4: '10.2.0.1/24')),
          throwsStateError,
        );

        expect(vpn.stops, 0, reason: 'alpha still owns the VPN service');
        expect(backend.deleted, ['n2']);
        expect(backend.attachCalls, [(0, ''), (9, 'n1')]);

        await backend.stop(['n1']);
        expect(vpn.stops, 1, reason: 'its owner can still stop it');
      },
    );

    test(
      'a failed attach after replacement restores the previous VPN config',
      () async {
        final vpn = _RecordingVpn(nextFd: 9);
        final backend = _TestAndroidBackend(vpn.record)
          ..tunSpecs['n1'] = const _FakeTunMember(
            addresses: ['10.1.0.1/24'],
            routes: ['10.1.0.0/24'],
          )
          ..tunSpecs['n2'] = const _FakeTunMember(
            addresses: ['10.2.0.1/24'],
            routes: ['10.2.0.0/24'],
          );
        addTearDown(backend.dispose);
        await backend.start('n1', _network(name: 'alpha', ipv4: '10.1.0.1/24'));
        backend.failNextAttachFd = 10;

        await expectLater(
          backend.start('n2', _network(name: 'beta', ipv4: '10.2.0.1/24')),
          throwsStateError,
        );

        expect(backend.deleted, ['n2']);
        expect(vpn.started, hasLength(3));
        expect(vpn.started.last.networkName, 'alpha');
        expect(vpn.stops, 0);
        expect(backend.attachCalls.last, (11, 'n1'));
      },
    );

    test(
      'a failed rollback establishment keeps the current FD for retry',
      () async {
        final vpn = _RecordingVpn(nextFd: 9);
        final backend = _TestAndroidBackend(vpn.record)
          ..tunSpecs['n1'] = const _FakeTunMember(
            addresses: ['10.1.0.1/24'],
            routes: ['10.1.0.0/24'],
          )
          ..tunSpecs['n2'] = const _FakeTunMember(
            addresses: ['10.2.0.1/24'],
            routes: ['10.2.0.0/24'],
          );
        addTearDown(backend.dispose);
        await backend.start('n1', _network(name: 'alpha', ipv4: '10.1.0.1/24'));
        vpn.failingNames.add('alpha');
        backend.failNextAttachFd = 10;

        await expectLater(
          backend.start('n2', _network(name: 'beta', ipv4: '10.2.0.1/24')),
          throwsStateError,
        );

        expect(vpn.stops, 0);
        expect(backend.attachCalls.last, (10, 'n1'));
        vpn.failingNames.clear();
        await backend.collectInfos();
        await pumpEventQueue();
        expect(vpn.started.last.networkName, 'alpha');
        expect(vpn.started.last.addresses, ['10.1.0.1/24']);
        expect(backend.attachCalls.last, (11, 'n1'));
      },
    );

    test('DHCP-pending startup defers VPN creation until collectInfos observes an address', () async {
      final vpn = _RecordingVpn(nextFd: 9);
      final backend = _TestAndroidBackend(vpn.record)
        ..tunSpecs['n1'] = const _FakeTunMember();
      addTearDown(backend.dispose);

      await backend.start('n1', _network(name: 'alpha'));
      expect(vpn.started, isEmpty);
      expect(backend.attachCalls, isEmpty);

      backend.tunSpecs['n1'] = const _FakeTunMember(
        addresses: ['10.126.126.5/24'],
        routes: ['10.126.126.0/24'],
      );
      await backend.collectInfos();
      await pumpEventQueue();

      expect(vpn.started, hasLength(1));
      expect(vpn.started.single.addresses, ['10.126.126.5/24']);
      expect(backend.attachCalls.last, (9, 'n1'));
    });

    test('DHCP-pending second network does not disrupt an already-running static VPN', () async {
      final vpn = _RecordingVpn(nextFd: 9);
      final backend = _TestAndroidBackend(vpn.record)
        ..tunSpecs['n1'] = const _FakeTunMember(
          addresses: ['10.1.0.1/24'],
          routes: ['10.1.0.0/24'],
        )
        ..tunSpecs['n2'] = const _FakeTunMember();
      addTearDown(backend.dispose);

      await backend.start('n1', _network(name: 'alpha', ipv4: '10.1.0.1/24'));
      await backend.start('n2', _network(name: 'beta'));

      expect(vpn.started, hasLength(1));
      expect(backend.attachCalls, [(9, 'n1')]);

      backend.tunSpecs['n2'] = const _FakeTunMember(
        addresses: ['10.2.0.5/24'],
        routes: ['10.2.0.0/24'],
      );
      await backend.collectInfos();
      await pumpEventQueue();

      expect(vpn.started, hasLength(2));
      expect(vpn.started.last.addresses, ['10.1.0.1/24', '10.2.0.5/24']);
      expect(backend.attachCalls.last, (10, 'n1,n2'));
    });

    test(
      'collectInfos reconciles VPN when DHCP or proxy routes change',
      () async {
        final vpn = _RecordingVpn(nextFd: 9);
        final backend = _TestAndroidBackend(vpn.record)
          ..tunSpecs['n1'] = const _FakeTunMember(
            addresses: ['10.126.126.1/24'],
            routes: ['10.126.126.0/24'],
          );
        addTearDown(backend.dispose);

        await backend.start('n1', _network(name: 'alpha'));
        expect(vpn.started.single.addresses, ['10.126.126.1/24']);

        backend.tunSpecs['n1'] = const _FakeTunMember(
          addresses: ['10.126.126.5/24'],
          routes: ['10.126.126.0/24', '192.168.50.0/24'],
        );
        await backend.collectInfos();
        await pumpEventQueue();

        expect(vpn.started, hasLength(2));
        expect(vpn.started.last.addresses, ['10.126.126.5/24']);
        expect(vpn.started.last.routes, ['10.126.126.0/24', '192.168.50.0/24']);
        expect(backend.attachCalls.last, (10, 'n1'));
      },
    );

    test('reconciliation retries after an attach failure', () async {
      final vpn = _RecordingVpn(nextFd: 9);
      final backend = _TestAndroidBackend(vpn.record)
        ..tunSpecs['n1'] = const _FakeTunMember(
          addresses: ['10.126.126.1/24'],
          routes: ['10.126.126.0/24'],
        );
      addTearDown(backend.dispose);
      await backend.start('n1', _network(name: 'alpha'));
      backend.failNextAttachFd = 10;
      backend.tunSpecs['n1'] = const _FakeTunMember(
        addresses: ['10.126.126.5/24'],
        routes: ['10.126.126.0/24'],
      );

      await backend.collectInfos();
      await pumpEventQueue();
      expect(vpn.started, hasLength(3));
      expect(vpn.started.last.addresses, ['10.126.126.1/24']);

      await backend.collectInfos();
      await pumpEventQueue();
      expect(vpn.started, hasLength(4));
      expect(vpn.started.last.addresses, ['10.126.126.5/24']);
    });

    test('a throwing stop keeps the VPN ownership for a retry', () async {
      final vpn = _RecordingVpn();
      final backend = _TestAndroidBackend(vpn.record)
        ..tunSpecs['n1'] = const _FakeTunMember(
          addresses: ['10.1.0.1/24'],
          routes: ['10.1.0.0/24'],
        );
      addTearDown(backend.dispose);
      await backend.start('n1', _network());
      vpn.stopError = StateError('the channel is gone');

      await expectLater(backend.stop(['n1']), throwsStateError);

      vpn.stopError = null;
      await backend.stop(['n1']);
      expect(vpn.stops, 2);
    });

    test(
      'a failed replacement during stop preserves the previous live FD',
      () async {
        final vpn = _RecordingVpn(nextFd: 7);
        final backend = _TestAndroidBackend(vpn.record)
          ..tunSpecs['n1'] = const _FakeTunMember(
            addresses: ['10.1.0.1/24'],
            routes: ['10.1.0.0/24'],
          )
          ..tunSpecs['n2'] = const _FakeTunMember(
            addresses: ['10.2.0.1/24'],
            routes: ['10.2.0.0/24'],
          );
        addTearDown(backend.dispose);
        await backend.start('n1', _network(name: 'alpha', ipv4: '10.1.0.1/24'));
        await backend.start('n2', _network(name: 'beta', ipv4: '10.2.0.1/24'));
        vpn.startError = StateError('replacement failed');

        await expectLater(backend.stop(['n2']), throwsStateError);

        expect(vpn.stops, 0);
        expect(backend.attachCalls.last, (8, 'n1'));
        vpn.startError = null;
        await backend.collectInfos();
        await pumpEventQueue();
        expect(vpn.started.last.networkName, 'alpha');

        await backend.stop(['n1']);
        expect(vpn.stops, 1);
      },
    );

    test('dispose tears down a VPN a failed stop left behind', () async {
      final vpn = _RecordingVpn();
      final backend = _TestAndroidBackend(vpn.record)
        ..tunSpecs['n1'] = const _FakeTunMember(
          addresses: ['10.1.0.1/24'],
          routes: ['10.1.0.0/24'],
        );
      await backend.start('n1', _network());
      vpn.stopError = StateError('the channel is gone');
      await expectLater(backend.stop(['n1']), throwsStateError);

      vpn.stopError = null;
      await backend.dispose();

      expect(vpn.stops, 2, reason: 'the abandoned VPN is stopped once more');
    });

    test('dispose stops no VPN when nothing owns one', () async {
      final vpn = _RecordingVpn();
      final backend = _TestAndroidBackend(vpn.record);
      await backend.start('n1', _network(noTun: true));

      await backend.dispose();

      expect(vpn.stops, 0);
    });

    test('disposing while a network runs releases the VPN once', () async {
      final vpn = _RecordingVpn();
      final backend = _TestAndroidBackend(vpn.record)
        ..tunSpecs['n1'] = const _FakeTunMember(
          addresses: ['10.1.0.1/24'],
          routes: ['10.1.0.0/24'],
        );
      await backend.start('n1', _network());

      await backend.dispose();
      expect(vpn.stops, 1);

      await backend.stop(['n1']);
      expect(vpn.stops, 1);
    });

    test(
      'handleVpnRevoked notifies onRevoked immediately and stops TUN members',
      () async {
        final vpn = _RecordingVpn(nextFd: 9);
        final revoked = <List<String>>[];
        final stopGate = Completer<void>();
        final backend = _TestAndroidBackend(vpn.record, onRevoked: revoked.add)
          ..tunSpecs['n1'] = const _FakeTunMember(
            addresses: ['10.1.0.1/24'],
            routes: ['10.1.0.0/24'],
          );
        addTearDown(backend.dispose);

        await backend.start('n1', _network(name: 'alpha', ipv4: '10.1.0.1/24'));
        await backend.start('n2', _network(name: 'beta', noTun: true));
        backend.attachCalls.clear();
        backend.deleted.clear();
        backend.collected = {
          'n2': {'peers': const <Object>[]},
        };
        backend.beforeDelete = () => stopGate.future;

        final revokeFuture = backend.handleVpnRevoked();
        await pumpEventQueue();

        expect(revoked, [
          ['n1'],
        ]);
        expect(backend.attachCalls, [(0, '')]);
        expect(backend.deleted, isEmpty);

        var collectCompleted = false;
        final collectFuture = backend.collectInfos().then((infos) {
          collectCompleted = true;
          return infos;
        });
        await pumpEventQueue();
        expect(collectCompleted, isFalse);

        stopGate.complete();
        await revokeFuture;
        final infos = await collectFuture;

        expect(backend.deleted, ['n1']);
        expect(infos.keys, ['n2']);
        expect(vpn.stops, 0);
      },
    );

    test('a no-TUN network asks for no VPN permission', () async {
      final vpn = _RecordingVpn();
      final backend = _TestAndroidBackend(vpn.record);
      addTearDown(backend.dispose);

      expect(await backend.tunAccess(_network(noTun: true)), TunAccess.granted);
      expect(vpn.permissions, 0);
    });

    test(
      'passes appProxy config on start and rebuilds VPN on applyAppProxy',
      () async {
        final vpn = _RecordingVpn();
        var currentProxy = AppProxyConfig.normalized(
          mode: AppProxyMode.allow,
          allowPackages: ['com.example.one'],
        );
        final backend =
            _TestAndroidBackend(vpn.record, appProxy: () => currentProxy)
              ..tunSpecs['n1'] = const _FakeTunMember(
                addresses: ['10.126.126.1/24'],
                routes: ['10.126.126.0/24'],
              );
        addTearDown(backend.dispose);

        // No-op when nothing is running.
        await backend.applyAppProxy(currentProxy);
        expect(vpn.started, isEmpty);

        await backend.start('n1', _network(ipv4: '10.126.126.1/24'));
        expect(vpn.started.single.appProxyMode, 'allow');
        expect(vpn.started.single.appProxyPackages, ['com.example.one']);

        // Unchanged config does not rebuild.
        await backend.applyAppProxy(currentProxy);
        expect(vpn.started.length, 1);

        // Changed config rebuilds VPN.
        currentProxy = AppProxyConfig.normalized(
          mode: AppProxyMode.deny,
          denyPackages: ['com.example.two'],
        );
        await backend.applyAppProxy(currentProxy);
        expect(vpn.started.length, 2);
        expect(vpn.started.last.appProxyMode, 'deny');
        expect(vpn.started.last.appProxyPackages, ['com.example.two']);
      },
    );

    test(
      'uses network count label when two disjoint TUN networks run together',
      () async {
        final vpn = _RecordingVpn(nextFd: 9);
        final backend = _TestAndroidBackend(vpn.record)
          ..tunSpecs['n1'] = const _FakeTunMember(
            addresses: ['10.1.0.1/24'],
            routes: ['10.1.0.0/24'],
          )
          ..tunSpecs['n2'] = const _FakeTunMember(
            addresses: ['10.2.0.1/24'],
            routes: ['10.2.0.0/24'],
          );
        addTearDown(backend.dispose);

        await backend.start('n1', _network(name: 'alpha', ipv4: '10.1.0.1/24'));
        await backend.start('n2', _network(name: 'beta', ipv4: '10.2.0.1/24'));

        expect(vpn.started, hasLength(2));
        expect(vpn.started.last.networkName, '2 networks');
        expect(backend.attachCalls.last, (10, 'n1,n2'));
      },
    );

    test('re-attaches surviving member onto new fd when dirty retry fails with unchanged VPN geometry', () async {
      final vpn = _RecordingVpn(nextFd: 9);
      var currentProxy = AppProxyConfig.normalized(mode: AppProxyMode.all);
      final backend =
          _TestAndroidBackend(vpn.record, appProxy: () => currentProxy)
            ..tunSpecs['n1'] = const _FakeTunMember(
              addresses: ['10.1.0.1/24'],
              routes: ['10.1.0.0/24'],
            );
      addTearDown(backend.dispose);

      await backend.start('n1', _network(name: 'alpha', ipv4: '10.1.0.1/24'));

      // Cause applyAppProxy to fail before establishing a new VPN fd, leaving
      // _vpnState.config = all and _dirty = true on fd 9.
      currentProxy = AppProxyConfig.normalized(
        mode: AppProxyMode.deny,
        denyPackages: ['com.example.two'],
      );
      vpn.failingNames.add('alpha');
      await expectLater(backend.applyAppProxy(currentProxy), throwsStateError);

      // Next dirty retry has previous.config == desired ('all'); if primary
      // attach fails on fd 10, rollback must re-attach 'n1' onto fd 10.
      vpn.failingNames.clear();
      currentProxy = AppProxyConfig.normalized(mode: AppProxyMode.all);
      backend.failNextAttachFd = 10;
      await backend.collectInfos();
      await pumpEventQueue();
      expect(vpn.stops, 0);
      expect(
        backend.attachCalls.where((call) => call == (10, 'n1')),
        hasLength(2),
      );

      // Dirty flag should now be cleared so the next collectInfos is a no-op.
      final callsBefore = backend.attachCalls.length;
      await backend.collectInfos();
      await pumpEventQueue();
      expect(backend.attachCalls.length, callsBefore);
    });

    test('patchConfig reconciles VPN only when MobileTunConfig changes and skips localOnly', () async {
      final vpn = _RecordingVpn(nextFd: 9);
      final backend = _TestAndroidBackend(vpn.record)
        ..tunSpecs['n1'] = const _FakeTunMember(
          addresses: ['10.1.0.1/24'],
          routes: ['10.1.0.0/24'],
        );
      addTearDown(backend.dispose);

      final initial = _network(name: 'alpha', ipv4: '10.1.0.1/24');
      await backend.start('n1', initial);
      expect(vpn.started, hasLength(1));

      // Local-only change: does not patch EasyTier or touch VPN.
      final localOnly = initial.copy()..autoStart = true;
      await backend.patchConfig('n1', initial, localOnly);
      expect(backend.patched, isEmpty);
      expect(vpn.started, hasLength(1));

      // Hot-patch with unchanged MobileTunConfig: patches EasyTier, no VPN restart.
      final hostChanged = localOnly.copy()..hostname = 'phone-host';
      await backend.patchConfig('n1', localOnly, hostChanged);
      expect(backend.patched, hasLength(1));
      expect(vpn.started, hasLength(1));

      // Hot-patch that alters routes reported by MobileTunConfig: reconciles VPN.
      backend.tunSpecs['n1'] = const _FakeTunMember(
        addresses: ['10.1.0.1/24'],
        routes: ['10.1.0.0/24', '192.168.50.0/24'],
      );
      final routeChanged = hostChanged.copy()..routes = ['192.168.50.0/24'];
      await backend.patchConfig('n1', hostChanged, routeChanged);
      expect(backend.patched, hasLength(2));
      expect(vpn.started, hasLength(2));
      expect(vpn.started.last.routes, ['10.1.0.0/24', '192.168.50.0/24']);
    });
  });
}
