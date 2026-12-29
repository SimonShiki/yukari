// The service these tests talk to listens on a Unix domain socket, which
// Windows does not have.
@TestOn('linux')
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:json_rpc_2/json_rpc_2.dart' show RpcException;
import 'package:path/path.dart' as p;
import 'package:yukari_core/backend/ipc/ipc_client.dart';
import 'package:yukari_core/backend/ipc/ipc_endpoint.dart';
import 'package:yukari_core/backend/ipc/ipc_server.dart';
import 'package:yukari_core/backend/service_backend.dart';
import 'package:yukari_core/backend/service_version.dart';
import 'package:yukari_core/daemon/service_daemon.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/storage/app_proxy_store.dart';
import 'package:yukari_core/storage/network_store.dart';
import 'package:yukari_core/system/app_proxy_android.dart';
import 'package:yukari_core/system/magic_dns_auto.dart';
import 'package:yukari_core/system/udp_broadcast_packet.dart';
import 'package:yukari_core/system/udp_broadcast_relay.dart';

import '../fake_backend.dart';
import '../networks_fixture.dart';

void main() {
  late NetworkStore store;
  late FakeBackend runtime;
  late ServiceDaemon daemon;
  late ServiceBackend client;
  late int locates;
  late _FakeMagicDnsSetup magicDns;
  late _FakeRelaySetup relay;
  late _FakeAppProxyRouting appProxyRouting;
  final logs = <String>[];

  Future<void> serve() async {
    final path = p.join(p.dirname(store.file.path), 'service.sock');
    final address = InternetAddress(path, type: InternetAddressType.unix);
    daemon = ServiceDaemon(
      store: NetworkStore(store.file, readOnly: true),
      backend: runtime,
      appProxyRouting: appProxyRouting,
      magicDns: magicDns,
      udpBroadcastRelay: relay,
      log: logs.add,
    );
    await daemon.start(await ServerSocket.bind(address, 0));
    client = ServiceBackend(() async {
      locates++;
      return IpcEndpoint(address, 0);
    });
    addTearDown(() async {
      await client.dispose();
      await daemon.stop();
    });
  }

  setUp(() async {
    logs.clear();
    locates = 0;
    magicDns = _FakeMagicDnsSetup();
    relay = _FakeRelaySetup();
    appProxyRouting = _FakeAppProxyRouting();
    store = temporaryStore();
    runtime = FakeBackend();
    await store.save({
      'n1': Network()..networkName = 'alpha',
      'n2': Network()
        ..networkName = 'beta'
        ..autoStart = true,
    });
  });

  test('starts the networks marked to start on boot', () async {
    await serve();
    expect(runtime.started.keys, ['n2']);
    expect(magicDns.started, isEmpty, reason: 'no Magic DNS asked for');
  });

  test('starts relay for boot and RPC networks with a TUN', () async {
    await store.save({
      'boot': Network()
        ..networkName = 'boot'
        ..autoStart = true
        ..flags.enableUdpBroadcastRelay = true,
      'no-tun': Network()
        ..networkName = 'no-tun'
        ..autoStart = true
        ..flags.enableUdpBroadcastRelay = true
        ..flags.noTun = true,
      'rpc': Network()
        ..networkName = 'rpc'
        ..flags.enableUdpBroadcastRelay = true,
    });
    await serve();
    expect(relay.active, {'boot'});
    await client.start('rpc', Network());
    expect(relay.active, {'boot', 'rpc'});
    final saved = await store.load();
    saved['rpc']!.networkName = 'renamed';
    await store.save(saved);
    await client.stop(['rpc']);
    expect(relay.active, {'boot'});
    await daemon.stop();
    expect(relay.active, isEmpty);
  });

  test(
    'applies app proxy on start, reloads via IPC, and reverts on stop',
    () async {
      final proxyStore = AppProxyStore.inDirectory(p.dirname(store.file.path));
      final initial = AppProxyConfig.normalized(
        mode: AppProxyMode.allow,
        allowPackages: ['com.example.a'],
      );
      await proxyStore.save(initial);
      await serve();

      expect(appProxyRouting.applied, [initial]);

      final updated = AppProxyConfig.normalized(
        mode: AppProxyMode.deny,
        denyPackages: ['com.example.b'],
      );
      await proxyStore.save(updated);
      await client.applyAppProxy(updated);

      expect(appProxyRouting.applied.last, updated);

      await daemon.stop();
      expect(appProxyRouting.reverted, greaterThanOrEqualTo(1));
    },
  );

  test('stops an active relay when a relaunch disables it', () async {
    await store.save({
      'rpc': Network()
        ..networkName = 'rpc'
        ..flags.enableUdpBroadcastRelay = true,
    });
    await serve();
    await client.start('rpc', Network());
    expect(relay.active, {'rpc'});

    final networks = await store.load();
    networks['rpc']!.flags.noTun = true;
    await store.save(networks);
    await client.start('rpc', Network());
    await pumpEventQueue();

    expect(relay.active, isEmpty);
  });

  Future<ServiceBackend> connectHandlers(
    Map<String, Object? Function()> handlers,
  ) async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final server = IpcServer(
      socket,
      methods: {
        for (final MapEntry(:key, :value) in handlers.entries)
          key: (_) => value(),
      },
    );
    addTearDown(server.close);
    final endpoint = IpcEndpoint(socket.address, socket.port);
    final custom = ServiceBackend(() async => endpoint);
    addTearDown(custom.dispose);
    return custom;
  }

  for (final (label, cancel) in [
    ('the RPC stop', () => client.stop(['rpc'])),
    ('daemon stop', () => daemon.stop()),
  ]) {
    test('cancels a relay that finishes setting up after $label', () async {
      await store.save({
        'rpc': Network()
          ..networkName = 'rpc'
          ..flags.enableUdpBroadcastRelay = true,
      });
      relay.gate = Completer<void>();
      await serve();
      await client.start('rpc', Network());
      await cancel();
      relay.gate!.complete();
      await pumpEventQueue();
      expect(relay.active, isEmpty);
    });
  }

  test(
    'an older relay start cannot remove a newer start tracking entry',
    () async {
      await store.save({
        'rpc': Network()
          ..networkName = 'rpc'
          ..flags.enableUdpBroadcastRelay = true,
      });
      final older = Completer<String?>();
      final newer = Completer<String?>();
      relay.gates.addAll([older, newer]);
      await serve();

      await client.start('rpc', Network());
      await client.start('rpc', Network());
      expect(relay.startCount, 2);

      older.complete(null);
      await pumpEventQueue();
      newer.complete('et_rpc');
      await pumpEventQueue();
      expect(relay.active, {'rpc'});

      await client.stop(['rpc']);
      expect(relay.active, isEmpty);
    },
  );

  test('sets Magic DNS up for a network it starts', () async {
    await store.save({'n1': _dnsNetwork('alpha')});
    await serve();

    await client.start('n1', Network());

    expect(magicDns.started, ['n1']);
  });

  test('sets Magic DNS up for boot networks, and skips no-TUN ones', () async {
    await store.save({
      'n1': _dnsNetwork('boot')..autoStart = true,
      'n2': _dnsNetwork('no-tun')
        ..autoStart = true
        ..flags.noTun = true,
    });
    await serve();

    expect(magicDns.started, ['n1']);
  });

  test('a start request does not wait for its Magic DNS setup', () async {
    await store.save({'n1': _dnsNetwork('alpha')});
    await serve();
    magicDns.gate = Completer<String?>();

    await client.start('n1', Network()).timeout(const Duration(seconds: 5));

    expect(magicDns.started, ['n1']);
    expect(
      magicDns.gate!.isCompleted,
      isFalse,
      reason: 'the RPC returned while the setup still waited for its interface',
    );

    await client.stop(['n1']);
    expect(magicDns.reverted, contains('n1'));

    // The interface appears after the stop: the run reverts what it set up.
    magicDns.gate!.complete('et_n1');
    await Future<void>.delayed(Duration.zero);

    expect(
      magicDns.applied,
      isEmpty,
      reason: 'the run that finished after the stop reverted its own interface',
    );
    expect(
      magicDns.reverted.where((id) => id == 'n1'),
      hasLength(2),
      reason: 'the stop request and the late-finishing run both reverted',
    );

    // The service stop still reverts everything the setup owns.
    await daemon.stop();
    expect(magicDns.revertAllCalls, 1);
  });

  test('boot auto-start does not wait for the Magic DNS setups', () async {
    await store.save({
      'n1': _dnsNetwork('first')..autoStart = true,
      'n2': _dnsNetwork('second')..autoStart = true,
    });
    magicDns.gate = Completer<String?>();

    await serve().timeout(const Duration(seconds: 5));

    expect(runtime.started.keys, [
      'n1',
      'n2',
    ], reason: 'the next network starts while the first DNS setup waits');
    expect(magicDns.started, ['n1', 'n2']);

    magicDns.gate!.complete(null);
    await Future<void>.delayed(Duration.zero);
  });

  test('runs saved networks by id and reports them to the app', () async {
    await serve();
    await client.start('n1', Network()..networkName = 'ignored');

    expect(runtime.started['n1']!.networkName, 'alpha');
    final networks = await store.load();
    final instances = await client.collect(networks);
    expect(instances.keys, unorderedEquals(['n1', 'n2']));
    expect(instances['n1']!.status, InstanceStatus.running);
    expect(client.status.value, BackendStatus.ready);
  });

  test('reads edits the app saved before starting', () async {
    await serve();
    await store.save({'n1': Network()..networkName = 'edited'});
    await client.start('n1', Network());
    expect(runtime.started['n1']!.networkName, 'edited');
  });

  test('refuses networks that are not saved', () async {
    await serve();
    await expectLater(client.start('nope', Network()), throwsException);
    expect(runtime.started.keys, isNot(contains('nope')));
  });

  test('stops instances by id', () async {
    await serve();
    await client.stop(['n2']);
    expect(runtime.stopped, ['n2']);
    expect(await client.collectInfos(), isEmpty);
  });

  test(
    'renaming a running network keeps collect, DNS, and stop working',
    () async {
      await store.save({'n1': _dnsNetwork('alpha')});
      await serve();
      await client.start('n1', Network());
      expect(magicDns.started, ['n1']);

      await store.save({'n1': _dnsNetwork('renamed')});
      final saved = await store.load();
      final instances = await client.collect(saved);
      expect(instances.keys, ['n1']);
      expect(instances['n1']!.network.networkName, 'renamed');

      await client.stop(['n1']);
      expect(runtime.stopped, ['n1']);
      expect(magicDns.reverted, contains('n1'));
      expect(await client.collectInfos(), isEmpty);
    },
  );

  test('an older Magic DNS start cannot revert a newer start', () async {
    await store.save({'n1': _dnsNetwork('alpha')});
    final older = Completer<String?>();
    final newer = Completer<String?>();
    magicDns.gates.addAll([older, newer]);
    await serve();

    await client.start('n1', Network());
    await client.start('n1', Network());
    expect(magicDns.started, ['n1', 'n1']);

    older.complete('et_old');
    await pumpEventQueue();
    expect(magicDns.reverted, isEmpty);

    newer.complete('et_new');
    await pumpEventQueue();
    expect(magicDns.applied['n1'], 'et_new');

    await client.stop(['n1']);
    expect(magicDns.reverted, ['n1']);
    expect(magicDns.applied, isEmpty);
  });

  test('reports its version, or none when it is unreachable', () async {
    await serve();
    final path = p.join(p.dirname(store.file.path), 'service.sock');
    final address = InternetAddress(path, type: InternetAddressType.unix);
    expect(
      await runningServiceVersion(IpcEndpoint(address, 0)),
      serviceVersion,
    );
    await daemon.stop();
    expect(await runningServiceVersion(IpcEndpoint(address, 0)), isNull);
  });

  test('opens the connection again without announcing a new check', () async {
    var checks = 0;
    final backend = ServiceBackend(() async {
      checks++;
      return IpcEndpoint(_missingAddress(store), 0);
    });
    addTearDown(backend.dispose);

    await expectLater(backend.collectInfos(), throwsException);
    expect(backend.status.value, BackendStatus.unavailable);

    // The next request tries the service again, but a check that fails again is
    // not announced as a new one: the pages showing the status must not flicker.
    final pending = backend.collectInfos();
    expect(backend.status.value, BackendStatus.unavailable);

    await expectLater(pending, throwsException);
    expect(checks, greaterThan(1), reason: 'the endpoint is read again');
    expect(backend.status.value, BackendStatus.unavailable);
  });

  test('finds the service again after it restarts', () async {
    await serve();
    await client.collectInfos();
    final socket = File(p.join(p.dirname(store.file.path), 'service.sock'));
    Future<void> until(BackendStatus status) async {
      for (var i = 0; client.status.value != status; i++) {
        if (i == 100) fail('Status stayed ${client.status.value}');
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    await daemon.stop();
    await until(BackendStatus.unavailable);
    if (await socket.exists()) await socket.delete();
    final restarted = ServiceDaemon(
      store: NetworkStore(store.file, readOnly: true),
      backend: FakeBackend(),
      log: logs.add,
    );
    await restarted.start(
      await ServerSocket.bind(
        InternetAddress(socket.path, type: InternetAddressType.unix),
        0,
      ),
    );
    addTearDown(restarted.stop);
    final published = locates;

    // Nothing reaches out on its own. The next request is what finds the
    // service that came back, at the endpoint it published when it restarted.
    await client.collectInfos();

    expect(
      locates,
      greaterThan(published),
      reason: 'the endpoint is read again, not reused',
    );
    expect(client.status.value, BackendStatus.ready);
  });

  test('disposes its status with it', () async {
    final backend = ServiceBackend(
      () async => IpcEndpoint(_missingAddress(store), 0),
    );

    await backend.dispose();

    expect(backend.status.disposed, isTrue);
  });

  test(
    'a service that answers after disposal cannot write the status',
    () async {
      final locate = Completer<IpcEndpoint>();
      final backend = ServiceBackend(() => locate.future);

      final pending = backend.collectInfos();
      await backend.dispose();
      locate.complete(IpcEndpoint(_missingAddress(store), 0));

      // The unreachable service is still reported as such: the status write in
      // the failure path is skipped, not thrown from.
      await expectLater(pending, throwsA(isA<ServiceUnavailableException>()));
    },
  );

  test('the default setup reads the address the backend assigned', () async {
    await store.save({'n1': _dnsNetwork('alpha')});
    final backend = CountingBackend(
      collected: () => {
        'n1': {
          'running': true,
          'my_node_info': {
            'peer_id': 1,
            'hostname': 'laptop',
            'virtual_ipv4': {
              'address': {'addr': 176061954},
              'network_length': 24,
            },
          },
        },
      },
    );
    final daemon = ServiceDaemon(
      store: NetworkStore(store.file, readOnly: true),
      backend: backend,
      log: logs.add,
    );
    addTearDown(daemon.stop);

    final setup = daemon.magicDns;
    expect(setup, isA<MagicDnsAuto>());

    final assigned = (setup as MagicDnsAuto).assignedAddress;
    expect(await assigned!('n1'), '10.126.126.2');
    expect(await assigned('gone'), isNull);
    expect(
      backend.collectInstanceCalls,
      2,
      reason: 'uses single-instance query',
    );
    expect(backend.collects, 0, reason: 'never collects every instance');
  });

  test('the daemon never writes the store', () {
    expect(
      () => ServiceDaemon(store: store, backend: runtime),
      throwsA(isA<AssertionError>()),
    );
  });

  test(
    'collectInfos accepts v13 JSON strings and rejects malformed entries',
    () async {
      Future<void> serve(
        Object? Function() reply, {
        required bool valid,
      }) async {
        final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final server = IpcServer(socket, methods: {'collect': (_) => reply()});
        addTearDown(server.close);
        final endpoint = IpcEndpoint(socket.address, socket.port);
        final client = ServiceBackend(() async => endpoint);
        addTearDown(client.dispose);
        if (valid) {
          final infos = await client.collectInfos();
          expect(infos['n1'], {'running': true});
        } else {
          await expectLater(client.collectInfos(), throwsFormatException);
        }
      }

      await serve(() => {'n1': '{"running":true}'}, valid: true);
      await serve(() => {'n1': 123}, valid: false);
    },
  );

  test('ServiceBackend with autoConnect=false defers _locate and dispose stops _open', () async {
    var locateCalls = 0;
    final gate = Completer<IpcEndpoint>();
    final lazy = ServiceBackend(() {
      locateCalls++;
      return gate.future;
    }, autoConnect: false);
    await Future<void>.delayed(Duration.zero);
    expect(locateCalls, 0);

    final pending = lazy.collectInfos();
    await Future<void>.delayed(Duration.zero);
    expect(locateCalls, 1);

    await lazy.dispose();
    gate.complete(IpcEndpoint(InternetAddress.loopbackIPv4, 1));
    await expectLater(pending, throwsA(isA<ServiceUnavailableException>()));
  });

  test(
    'ServiceDaemon recovers system DNS on Linux startup and tolerates failures',
    () async {
      runtime.recoverError = StateError('resolv.conf locked');
      await serve();
      expect(runtime.recoverCalls, 1);
      expect(
        logs.any((l) => l.contains('Could not recover system DNS')),
        isTrue,
      );
    },
  );

  test('daemon does not expose callJsonRpc over IPC', () async {
    await serve();
    final endpoint = IpcEndpoint(
      InternetAddress(
        p.join(p.dirname(store.file.path), 'service.sock'),
        type: InternetAddressType.unix,
      ),
      0,
    );
    final raw = await connectIpc(endpoint);
    addTearDown(raw.close);
    await expectLater(
      raw.sendRequest('callJsonRpc', {
        'serviceName': 'api.config.ConfigRpcService',
        'methodName': 'PatchConfig',
        'payload': <String, Object?>{},
      }),
      throwsA(isA<RpcException>().having((e) => e.code, 'code', -32601)),
    );
  });

  test('daemon patches hot and local-only edits without restarting and enforces guards', () async {
    await store.save({'n1': _dnsNetwork('alpha')});
    await serve();
    final initial = (await store.load())['n1']!;
    await client.start('n1', initial);
    expect(runtime.started.keys, ['n1']);
    expect(magicDns.started, ['n1']);

    // Local-only edit: updates daemon snapshot without calling backend.patchConfig.
    final localNext = initial.copy()..autoStart = true;
    await store.save({'n1': localNext});
    await client.patchConfig('n1', initial, localNext);
    expect(runtime.patched, isEmpty);
    expect(runtime.stopped, isEmpty);

    // Hot edit including DNS zone change: patches in place and restarts Magic DNS.
    final dnsNext = localNext.copy()
      ..hostname = 'hot-alpha'
      ..dns = DnsConfig(domain: 'mesh.local');
    await store.save({'n1': dnsNext});
    await client.patchConfig('n1', localNext, dnsNext);
    expect(runtime.patched, hasLength(1));
    expect(runtime.stopped, isEmpty);
    expect(magicDns.reverted, ['n1']);
    expect(magicDns.started, ['n1', 'n1']);

    // Out-of-band disk change requiring restart must be rejected by daemon.
    final restartOnDisk = dnsNext.copy()..ipv4 = '10.9.0.1/24';
    await store.save({'n1': restartOnDisk});
    final fakeHot = dnsNext.copy()..hostname = 'sneaky';
    await expectLater(
      client.patchConfig('n1', dnsNext, fakeHot),
      throwsA(isA<RpcException>()),
    );

    // Privileged setting on disk must be rejected by daemon.
    final privileged = dnsNext.copy()..credentialFile = '/etc/shadow';
    await store.save({'n1': privileged});
    await expectLater(
      client.patchConfig('n1', dnsNext, fakeHot),
      throwsA(isA<RpcException>()),
    );

    // Stopping removes running config so subsequent patch is rejected.
    await store.save({'n1': dnsNext});
    await client.stop(['n1']);
    await expectLater(
      client.patchConfig('n1', dnsNext, fakeHot),
      throwsA(isA<RpcException>()),
    );
  });

  test('forwards getAclStats over IPC, tolerates missing and legacy daemon, and rejects bad payloads', () async {
    await serve();
    expect(await client.getAclStats('n1'), isNull);

    runtime.aclStats['n1'] = AclStats(
      global: const {'CacheMaxSize': 1024, 'CacheSize': 2},
      rules: [
        AclRuleStat(
          rule: AclRule(
            name: 'allow_ssh',
            action: AclAction.allow,
            protocol: AclProtocol.tcp,
            ports: ['22'],
          ),
          packetCount: 15,
          byteCount: 2048,
        ),
      ],
      connTrack: const [
        AclConnTrackEntry(
          srcAddr: '10.0.0.1:50000',
          dstAddr: '10.0.0.2:22',
          protocol: AclProtocol.tcp,
          state: 'Established',
          packetCount: 15,
          byteCount: 2048,
        ),
      ],
    );
    final stats = await client.getAclStats('n1');
    expect(stats, isNotNull);
    expect(stats!.global['CacheMaxSize'], 1024);
    expect(stats.rules.single.rule.name, 'allow_ssh');
    expect(stats.rules.single.packetCount, 15);
    expect(stats.connTrack.single.state, 'Established');

    Future<ServiceBackend> connectCustom(Object? Function() handler) async {
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final server = IpcServer(
        socket,
        methods: {'getAclStats': (_) => handler()},
      );
      addTearDown(server.close);
      final endpoint = IpcEndpoint(socket.address, socket.port);
      final custom = ServiceBackend(() async => endpoint);
      addTearDown(custom.dispose);
      return custom;
    }

    final legacy = await connectCustom(
      () => throw RpcException.methodNotFound('getAclStats'),
    );
    expect(await legacy.getAclStats('n1'), isNull);

    final malformed = await connectCustom(() => 'not-an-object');
    await expectLater(malformed.getAclStats('n1'), throwsFormatException);
  });

  test(
    'forwards collectInstanceInfo, drainInstanceEvents, and instanceChanges',
    () async {
      await serve();
      await client.start('n1', Network());
      final event = runtime.pushEvent('n1', {'PeerAdded': 7});

      final info = await client.collectInstanceInfo('n1');
      expect(info, isNotNull);
      expect(info!['running'], isTrue);
      expect(await client.collectInstanceInfo('missing'), isNull);

      final drained = await client.drainInstanceEvents(
        'n1',
        afterSeq: 0,
        limit: 10,
      );
      expect(drained, isNotNull);
      expect(drained!.latestSeq, event.seq);
      expect(drained.dropped, isFalse);
      expect(drained.events.single.seq, event.seq);
      expect(await client.drainInstanceEvents('missing'), isNull);

      final received = Completer<void>();
      final sub = client.instanceChanges.listen((_) {
        if (!received.isCompleted) received.complete();
      });
      addTearDown(sub.cancel);
      runtime.notifyChange();
      await received.future.timeout(const Duration(seconds: 2));
    },
  );

  test(
    'new IPC methods fall back on legacy daemon and reject malformed payloads',
    () async {
      final legacyDrain = await connectHandlers({
        'drainInstanceEvents': () =>
            throw RpcException.methodNotFound('drainInstanceEvents'),
      });
      expect(await legacyDrain.drainInstanceEvents('n1'), isNull);
      await expectLater(
        (await connectHandlers({'collectInstanceInfo': () => 42}))
            .collectInstanceInfo('n1'),
        throwsFormatException,
      );
      await expectLater(
        (await connectHandlers({'drainInstanceEvents': () => 'bad'}))
            .drainInstanceEvents('n1'),
        throwsFormatException,
      );

      final legacyInfo = await connectHandlers({
        'collectInstanceInfo': () =>
            throw RpcException.methodNotFound('collectInstanceInfo'),
        'collect': () => {
          'n1': {'running': true},
        },
      });
      expect(await legacyInfo.collectInstanceInfo('n1'), {'running': true});

      var collects = 0;
      final modernNull = await connectHandlers({
        'collectInstanceInfo': () => null,
        'collect': () {
          collects++;
          return {
            'n1': {'running': true},
          };
        },
      });
      expect(await modernNull.collectInstanceInfo('n1'), isNull);
      expect(collects, 0);

      expect(
        (await (await connectHandlers({
          'probeNat': () => throw RpcException.methodNotFound('probeNat'),
        })).probeNat()).natType,
        NatType.unknown,
      );
      await expectLater(
        (await connectHandlers({'probeNat': () => null})).probeNat(),
        throwsFormatException,
      );
      await (await connectHandlers({
        'reloadAppProxy': () =>
            throw RpcException.methodNotFound('reloadAppProxy'),
      })).applyAppProxy(const AppProxyConfig());
    },
  );

  test('forwards setLogLevel and drainRuntimeLogs, validates params, and handles legacy daemons', () async {
    await serve();
    await client.setLogLevel(RuntimeLogLevel.debug);
    expect(runtime.logLevels, [RuntimeLogLevel.debug]);

    final first = runtime.pushRuntimeLog(
      level: RuntimeLogLevel.info,
      target: 'CORE',
      message: 'first',
    );
    final second = runtime.pushRuntimeLog(
      level: RuntimeLogLevel.debug,
      target: 'CORE::peer',
      message: 'second',
    );
    final third = runtime.pushRuntimeLog(
      level: RuntimeLogLevel.warn,
      target: 'CORE::tun',
      message: 'third',
    );

    final batch = await client.drainRuntimeLogs(afterSeq: first.seq, limit: 1);
    expect(batch.latestSeq, third.seq);
    expect(batch.dropped, isFalse);
    expect(batch.entries, [second]);

    runtime.dropRuntimeLogsBefore(third.seq);
    final droppedBatch = await client.drainRuntimeLogs(afterSeq: 0, limit: 10);
    expect(droppedBatch.dropped, isTrue);
    expect(droppedBatch.entries, [third]);

    final raw = await connectIpc(
      IpcEndpoint(
        InternetAddress(
          p.join(p.dirname(store.file.path), 'service.sock'),
          type: InternetAddressType.unix,
        ),
        0,
      ),
    );
    addTearDown(raw.close);
    await expectLater(
      raw.sendRequest('setLogLevel', {'level': 'bogus'}),
      throwsA(isA<RpcException>().having((e) => e.code, 'code', -32602)),
    );
    await expectLater(
      raw.sendRequest('drainRuntimeLogs', {'afterSeq': -1, 'limit': 10}),
      throwsA(isA<RpcException>().having((e) => e.code, 'code', -32602)),
    );
    await expectLater(
      raw.sendRequest('drainRuntimeLogs', {'afterSeq': 0, 'limit': -1}),
      throwsA(isA<RpcException>().having((e) => e.code, 'code', -32602)),
    );

    final legacySet = await connectHandlers({
      'setLogLevel': () => throw RpcException.methodNotFound('setLogLevel'),
    });
    await legacySet.setLogLevel(RuntimeLogLevel.trace);

    final legacyDrain = await connectHandlers({
      'drainRuntimeLogs': () =>
          throw RpcException.methodNotFound('drainRuntimeLogs'),
    });
    final empty = await legacyDrain.drainRuntimeLogs();
    expect(empty.latestSeq, 0);
    expect(empty.dropped, isFalse);
    expect(empty.entries, isEmpty);

    final malformedDrain = await connectHandlers({
      'drainRuntimeLogs': () => 'not-an-object',
    });
    await expectLater(malformedDrain.drainRuntimeLogs(), throwsFormatException);
  });

  group('background policy and drop resilience', () {
    test('background socket drop stays ready until resume reconnects', () async {
      final sockets = <Socket>[];
      final listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      listener.listen((socket) {
        sockets.add(socket);
        IpcServer(
          _SingleSocketServer(socket),
          methods: {
            'collect': (_) => {
              'n1': {'running': true},
            },
          },
        );
      });
      addTearDown(() async {
        await listener.close();
        for (final socket in sockets) {
          socket.destroy();
        }
      });
      final endpoint = IpcEndpoint(listener.address, listener.port);
      final backend = ServiceBackend(() async => endpoint);
      final transitions = <BackendStatus>[];
      final stop = backend.status.subscribe(transitions.add);
      addTearDown(() async {
        stop();
        await backend.dispose();
      });

      await backend.collectInfos();
      expect(backend.status.value, BackendStatus.ready);
      transitions.clear();

      // Drop socket while backgrounded: must NOT report unavailable.
      backend.setAppForeground(false);
      for (final socket in sockets) {
        socket.destroy();
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(backend.status.value, BackendStatus.ready);
      expect(transitions, isNot(contains(BackendStatus.unavailable)));

      // Returning to foreground reconnects cleanly without flickering.
      backend.setAppForeground(true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(backend.status.value, BackendStatus.ready);
      expect(transitions, isNot(contains(BackendStatus.unavailable)));
      expect(sockets.length, greaterThanOrEqualTo(2));

      // If the daemon genuinely stopped while backgrounded, resume detects it.
      backend.setAppForeground(false);
      await listener.close();
      for (final socket in sockets) {
        socket.destroy();
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(backend.status.value, BackendStatus.ready);

      backend.setAppForeground(true);
      for (var i = 0; backend.status.value != BackendStatus.unavailable; i++) {
        if (i == 100) fail('Status stayed ${backend.status.value}');
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(backend.status.value, BackendStatus.unavailable);
    });

    test(
      'foreground drop reconnects once without unavailable flicker',
      () async {
        final sockets = <Socket>[];
        final listener = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        listener.listen((socket) {
          sockets.add(socket);
          IpcServer(
            _SingleSocketServer(socket),
            methods: {
              'collect': (_) => {
                'n1': {'running': true},
              },
            },
          );
        });
        addTearDown(() async {
          await listener.close();
          for (final s in sockets) {
            s.destroy();
          }
        });

        var locates = 0;
        final backend = ServiceBackend(() async {
          locates++;
          return IpcEndpoint(listener.address, listener.port);
        });
        final transitions = <BackendStatus>[];
        final stop = backend.status.subscribe(transitions.add);
        addTearDown(() async {
          stop();
          await backend.dispose();
        });

        await backend.collectInfos();
        expect(backend.status.value, BackendStatus.ready);
        final locatesBefore = locates;
        transitions.clear();
        final beforeDrop = sockets.length;

        // Drop the live socket while in the foreground.
        sockets.last.destroy();
        for (var i = 0; sockets.length <= beforeDrop; i++) {
          if (i == 100) fail('Did not silently reconnect');
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(backend.status.value, BackendStatus.ready);
        expect(transitions, isNot(contains(BackendStatus.unavailable)));
        expect(locates, greaterThan(locatesBefore));
      },
    );

    test(
      'read request retries once when reused socket drops mid-flight',
      () async {
        final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final ipc = IpcServer(
          server,
          methods: {
            'collect': (_) => {
              'n1': {'running': true},
            },
          },
        );
        addTearDown(ipc.close);

        var dropNextCollect = false;
        final proxy = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(proxy.close);
        proxy.listen((clientSocket) async {
          final upstream = await Socket.connect(server.address, server.port);
          var forwarded = 0;
          clientSocket.listen(
            (data) {
              forwarded++;
              // Frame 1 is hello; frame 2 is first collect; frame 3 is second collect.
              if (dropNextCollect && forwarded >= 1) {
                dropNextCollect = false;
                clientSocket.destroy();
                upstream.destroy();
                return;
              }
              upstream.add(data);
            },
            onDone: upstream.destroy,
            onError: (_) => upstream.destroy(),
          );
          upstream.listen(
            clientSocket.add,
            onDone: clientSocket.destroy,
            onError: (_) => clientSocket.destroy(),
          );
        });

        final backend = ServiceBackend(
          () async => IpcEndpoint(proxy.address, proxy.port),
        );
        addTearDown(backend.dispose);

        expect((await backend.collectInfos()).keys, ['n1']);
        dropNextCollect = true;
        expect((await backend.collectInfos()).keys, ['n1']);
        expect(backend.status.value, BackendStatus.ready);
      },
    );

    test('foreground drop stops after one failed immediate disconnect without looping', () async {
      var connections = 0;
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((socket) {
        connections++;
        final ipc = IpcServer(
          _SingleSocketServer(socket),
          methods: {'collect': (_) => <String, Object?>{}},
        );
        // Drop immediately after a tiny window once hello is answered.
        Timer(const Duration(milliseconds: 30), () => unawaited(ipc.close()));
      });

      final backend = ServiceBackend(
        () async => IpcEndpoint(server.address, server.port),
      );
      addTearDown(backend.dispose);

      await backend.collectInfos();
      for (var i = 0; backend.status.value != BackendStatus.unavailable; i++) {
        if (i == 100) {
          fail(
            'Status stayed ${backend.status.value} (connections: $connections)',
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(connections, 2);
      expect(backend.status.value, BackendStatus.unavailable);
    });
  });
}

/// A network with Magic DNS on.
Network _dnsNetwork(String name) => Network()
  ..networkName = name
  ..flags = (NetworkFlags()..acceptDns = true);

/// Records the Magic DNS setup the service asked for.
final class _FakeMagicDnsSetup implements MagicDnsSetup {
  final started = <String>[];
  final reverted = <String>[];
  final applied = <String, String>{};
  var revertAllCalls = 0;

  /// When set, [start] waits for it: a setup whose interface never appears.
  Completer<String?>? gate;
  final gates = <Completer<String?>>[];

  @override
  bool appliesTo(Network network) =>
      network.flags.acceptDns && !network.flags.noTun;

  @override
  Future<String?> start(String networkId, Network network) async {
    if (!appliesTo(network)) return null;
    started.add(networkId);
    final index = started.length - 1;
    final waiting = index < gates.length ? gates[index] : gate;
    final interface = waiting == null ? 'et_$networkId' : await waiting.future;
    if (interface != null) applied[networkId] = interface;
    return interface;
  }

  @override
  Future<void> revert(String networkId) async {
    reverted.add(networkId);
    applied.remove(networkId);
  }

  @override
  Future<void> revertAll() async => revertAllCalls++;
}

/// An endpoint with no service listening beside [store].
InternetAddress _missingAddress(NetworkStore store) => InternetAddress(
  p.join(p.dirname(store.file.path), 'missing.sock'),
  type: InternetAddressType.unix,
);

final class _FakeRelaySetup implements UdpBroadcastRelaySetup {
  final active = <String>{};
  final gates = <Completer<String?>>[];
  Completer<void>? gate;
  var startCount = 0;

  @override
  bool appliesTo(Network network) => udpBroadcastRelayRequested(network.flags);

  @override
  Future<String?> start(String networkId, Network network) async {
    final index = startCount++;
    if (index < gates.length) {
      final interface = await gates[index].future;
      if (interface == null) return null;
      active.add(networkId);
      return interface;
    }
    if (gate case final pending?) await pending.future;
    active.add(networkId);
    return 'et_$networkId';
  }

  @override
  Future<void> stop(String networkId) async => active.remove(networkId);

  @override
  Future<void> stopAll() async => active.clear();
}

final class _FakeAppProxyRouting implements AppProxyRouting {
  final applied = <AppProxyConfig>[];
  var reverted = 0;

  @override
  Future<void> apply(AppProxyConfig config) async => applied.add(config);

  @override
  Future<void> revert() async => reverted++;
}

final class _SingleSocketServer extends Stream<Socket> implements ServerSocket {
  _SingleSocketServer(this._socket);

  final Socket _socket;
  final _controller = StreamController<Socket>();
  bool _emitted = false;

  @override
  InternetAddress get address => _socket.address;

  @override
  int get port => _socket.port;

  @override
  Future<ServerSocket> close() async {
    if (!_controller.isClosed) await _controller.close();
    _socket.destroy();
    return this;
  }

  @override
  StreamSubscription<Socket> listen(
    void Function(Socket event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    if (!_emitted) {
      _emitted = true;
      _controller.add(_socket);
    }
    return _controller.stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}
