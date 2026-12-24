import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yukari_cli/src/cli/runner.dart';
import 'package:yukari_cli/src/errors.dart';
import 'package:yukari_core/diagnostics/stun_probe.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/storage/network_store.dart';

import 'test_support.dart';

void main() {
  late String dataDir;

  setUp(() async {
    dataDir = createTempDataDir();
    final netA = Network()
      ..networkName = 'alpha'
      ..listeners = ['tcp://0.0.0.0:11010'];
    final netB = Network()
      ..networkName = 'beta'
      ..listeners = ['tcp://0.0.0.0:11010'];
    final netPriv = Network()
      ..networkName = 'priv'
      ..credentialFile = '/etc/shadow';
    await NetworkStore.inDirectory(dataDir)
        .save({'id-a': netA, 'id-b': netB, 'id-priv': netPriv});
  });

  test(
    'status returns exit 2 and valid JSON when service is offline',
    () async {
      final out = StringBuffer();
      final backend = FakeCliBackend(unavailable: true);

      final code = await runYukariCli(
        ['--data-dir', dataDir, '--json', 'status'],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: backend),
        out: out,
      );

      expect(code, CliExitCode.serviceUnavailable);
      final json = jsonDecode(out.toString()) as Map<String, Object?>;
      expect(json['reachable'], isFalse);
      expect(json['savedNetworkCount'], 3);
      expect(backend.disposed, isTrue);
    },
  );

  test(
    'network inspect converts latency_us to latencyMs and truncates events',
    () async {
      final out = StringBuffer();
      final backend = FakeCliBackend(
        rawInfos: {
          'id-a': sampleInstanceJson(
            events: [for (var i = 0; i < 25; i++) 'ev-$i'],
            peers: [
              samplePeerPair(
                peerId: 2002,
                hostname: 'peer-1',
                direct: true,
                latencyUs: 15500,
              ),
            ],
          ),
        },
      );

      final code = await runYukariCli(
        ['--data-dir', dataDir, '--json', 'network', 'inspect', 'alpha'],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: backend),
        out: out,
      );

      expect(code, CliExitCode.ok);
      final json = jsonDecode(out.toString()) as Map<String, Object?>;
      expect(json['id'], 'id-a');
      expect((json['events'] as List).length, 20);
      expect((json['events'] as List).first, 'ev-5');
      final peers = json['peers'] as List;
      expect((peers.single as Map)['latencyMs'], 15.5);
    },
  );

  test(
    'config validate catches privilegedSetting and listener conflicts',
    () async {
      final filePath = p.join(dataDir, 'candidate.toml');
      await File(filePath).writeAsString('''
rpc_portal = "0.0.0.0:15888"
listeners = ["tcp://0.0.0.0:11010"]
[network_identity]
network_name = "candidate"
''');
      final out = StringBuffer();
      final backend = FakeCliBackend();

      final code = await runYukariCli(
        ['--data-dir', dataDir, '--json', 'config', 'validate', filePath],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: backend),
        out: out,
      );

      expect(code, CliExitCode.validationError);
      final json = jsonDecode(out.toString()) as Map<String, Object?>;
      expect(json['valid'], isFalse);
      expect(json['policyAllowed'], isFalse);
      final categories = (json['issues'] as List)
          .map((e) => (e as Map)['category'])
          .toSet();
      expect(categories, containsAll(['conflict', 'policy']));
    },
  );

  test(
    'diagnose skips STUN by default and probes only with --probe-nat',
    () async {
      var probeCalls = 0;
      Future<NatProbe> fakeProbe() async {
        probeCalls++;
        return const NatProbe(
          publicAddress: '198.51.100.2',
          natType: NatType.fullCone,
        );
      }

      final backend1 = FakeCliBackend(
        rawInfos: {
          'id-a': sampleInstanceJson(
            peers: [
              samplePeerPair(peerId: 2, hostname: 'p2', direct: false),
              samplePeerPair(peerId: 3, hostname: 'p3', direct: true),
            ],
          ),
          'id-b': sampleInstanceJson(running: false, errorMsg: 'tun failed'),
        },
      );
      final out1 = StringBuffer();
      final code1 = await runYukariCli(
        ['--data-dir', dataDir, '--json', 'diagnose'],
        environmentBuilder: (dir) => testEnvironment(
          dataDir: dir ?? dataDir,
          backend: backend1,
          probeNat: fakeProbe,
        ),
        out: out1,
      );
      expect(code1, CliExitCode.ok);
      expect(probeCalls, 0);
      final json1 = jsonDecode(out1.toString()) as Map<String, Object?>;
      expect(json1['natProbe'], isNull);
      expect((json1['portConflicts'] as List), hasLength(1));
      expect((json1['policyViolations'] as List), hasLength(1));
      expect((json1['failedInstances'] as List), hasLength(1));
      expect((json1['relaySummary'] as Map)['relayRatio'], 0.5);

      final out2 = StringBuffer();
      final backend2 = FakeCliBackend(rawInfos: {'id-a': sampleInstanceJson()});
      final code2 = await runYukariCli(
        ['--data-dir', dataDir, '--json', 'diagnose', '--probe-nat'],
        environmentBuilder: (dir) => testEnvironment(
          dataDir: dir ?? dataDir,
          backend: backend2,
          probeNat: fakeProbe,
        ),
        out: out2,
      );
      expect(code2, CliExitCode.ok);
      expect(probeCalls, 1);
      final json2 = jsonDecode(out2.toString()) as Map<String, Object?>;
      expect(json2['natProbe'], {
        'publicAddress': '198.51.100.2',
        'natType': 'fullCone',
      });
    },
  );

  test(
    'network start/restart block privilegedSetting locally before IPC',
    () async {
      final backend = FakeCliBackend();
      final out = StringBuffer();

      final startCode = await runYukariCli(
        ['--data-dir', dataDir, '--json', 'network', 'start', 'priv'],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: backend),
        out: out,
      );
      expect(startCode, CliExitCode.validationError);
      expect(backend.started, isEmpty);

      final restartCode = await runYukariCli(
        ['--data-dir', dataDir, '--json', 'network', 'restart', 'priv'],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: backend),
        out: StringBuffer(),
      );
      expect(restartCode, CliExitCode.validationError);
      expect(backend.stopped, isEmpty);
      expect(backend.started, isEmpty);
    },
  );

  test('network stop --all and usage errors behave as specified', () async {
    final backend = FakeCliBackend(
      rawInfos: {'id-a': sampleInstanceJson(), 'id-b': sampleInstanceJson()},
    );
    final stopCode = await runYukariCli(
      ['--data-dir', dataDir, 'network', 'stop', '--all'],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: backend),
      out: StringBuffer(),
    );
    expect(stopCode, CliExitCode.ok);
    expect(backend.stopped, ['id-a', 'id-b']);

    final err = StringBuffer();
    final out = StringBuffer();
    final usageCode = await runYukariCli(
      ['network', 'stop'],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
      out: out,
      err: err,
    );
    expect(usageCode, CliExitCode.usageError);
    expect(out.toString(), isEmpty);
    expect(err.toString(), isNotEmpty);
  });

  test('offline list/inspect, diagnose probeNat failure, status args, --json handling, and FormatException sanitization', () async {
    final offlineBackend = FakeCliBackend(unavailable: true);

    final listOut = StringBuffer();
    final listCode = await runYukariCli(
      ['--data-dir', dataDir, '--json', 'network', 'list'],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: offlineBackend),
      out: listOut,
    );
    expect(listCode, CliExitCode.ok);
    expect(
      (jsonDecode(listOut.toString()) as Map<String, Object?>)['networks'],
      hasLength(3),
    );

    final inspectOut = StringBuffer();
    final inspectCode = await runYukariCli(
      ['--data-dir', dataDir, '--json', 'network', 'inspect', 'alpha'],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: offlineBackend),
      out: inspectOut,
    );
    expect(inspectCode, CliExitCode.ok);
    expect((jsonDecode(inspectOut.toString()) as Map)['status'], 'stopped');

    final diagOut = StringBuffer();
    final diagCode = await runYukariCli(
      ['--data-dir', dataDir, '--json', 'diagnose', '--probe-nat'],
      environmentBuilder: (dir) => testEnvironment(
        dataDir: dir ?? dataDir,
        backend: FakeCliBackend(rawInfos: {'id-a': sampleInstanceJson()}),
        probeNat: () =>
            Future.error(const SocketException('network unreachable')),
      ),
      out: diagOut,
    );
    expect(diagCode, CliExitCode.ok);
    final diagJson = jsonDecode(diagOut.toString()) as Map<String, Object?>;
    expect(
      (diagJson['findings'] as List).join('\n'),
      contains('STUN NAT probe failed'),
    );

    final statusExtraCode = await runYukariCli(
      ['--data-dir', dataDir, 'status', 'unexpected'],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: offlineBackend),
      out: StringBuffer(),
      err: StringBuffer(),
    );
    expect(statusExtraCode, CliExitCode.usageError);

    final jsonUsageOut = StringBuffer();
    final jsonUsageCode = await runYukariCli(
      ['--json', 'status', '--no-such-flag'],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: offlineBackend),
      out: jsonUsageOut,
      err: StringBuffer(),
    );
    expect(jsonUsageCode, CliExitCode.usageError);
    expect((jsonDecode(jsonUsageOut.toString()) as Map)['code'], 'usage_error');

    final dataDirEdgeOut = StringBuffer();
    final dataDirEdgeErr = StringBuffer();
    await runYukariCli(
      ['--data-dir', '--json', 'status'],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: offlineBackend),
      out: dataDirEdgeOut,
      err: dataDirEdgeErr,
    );
    expect(dataDirEdgeOut.toString().trim(), isNot(startsWith('{')));

    final sanitized = safeErrorMessage(
      const FormatException('bad syntax', 'SECRET_SHOULD_NOT_LEAK', 4),
    );
    expect(sanitized, isNot(contains('SECRET_SHOULD_NOT_LEAK')));
    expect(sanitized, contains('bad syntax'));
  });
}
