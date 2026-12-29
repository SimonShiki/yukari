import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yukari_cli/src/cli/runner.dart';
import 'package:yukari_cli/src/errors.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/storage/network_store.dart';

import 'test_support.dart';

void main() {
  late String dataDir;

  setUp(() {
    dataDir = createTempDataDir();
  });

  test(
    'network create assigns non-conflicting listeners and hides secret',
    () async {
      final out = StringBuffer();
      final err = StringBuffer();
      final backend = FakeCliBackend();

      final code = await runYukariCli(
        [
          '--data-dir',
          dataDir,
          '--json',
          'network',
          'create',
          'office',
          '--secret',
          'TOP_SECRET_CREATE',
          '--peer',
          'tcp://example.com:11010',
        ],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: backend),
        out: out,
        err: err,
      );

      expect(code, CliExitCode.ok);
      expect(out.toString(), isNot(contains('TOP_SECRET_CREATE')));
      expect(err.toString(), contains('--secret is deprecated'));

      final json = jsonDecode(out.toString()) as Map<String, Object?>;
      expect(json['ok'], isTrue);
      expect(json['hasSecret'], isTrue);

      final loaded = await NetworkStore.inDirectory(dataDir).load();
      expect(loaded, hasLength(1));
      final net = loaded.values.single;
      expect(net.networkName, 'office');
      expect(net.networkSecret, 'TOP_SECRET_CREATE');
      expect(net.listeners.map((u) => u.toString()), [
        'tcp://0.0.0.0:11010',
        'udp://0.0.0.0:11010',
      ]);

      // Creating a duplicate name fails with exit code 3.
      final dupCode = await runYukariCli(
        ['--data-dir', dataDir, '--json', 'network', 'create', 'office'],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: backend),
        out: StringBuffer(),
      );
      expect(dupCode, CliExitCode.validationError);
    },
  );

  test('network create accepts dynamic port 0 listeners', () async {
    final out = StringBuffer();
    final backend = FakeCliBackend();

    final code = await runYukariCli(
      [
        '--data-dir',
        dataDir,
        '--json',
        'network',
        'create',
        'dynamic-net',
        '--listener',
        'tcp://0.0.0.0:0',
        '--listener',
        'udp://0.0.0.0:0',
      ],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: backend),
      out: out,
    );

    expect(code, CliExitCode.ok);
    final loaded = await NetworkStore.inDirectory(dataDir).load();
    expect(loaded.values.single.listeners.map((u) => u.toString()), [
      'tcp://0.0.0.0:0',
      'udp://0.0.0.0:0',
    ]);
  });

  test(
    'network update preserves secrets and enforces expectedUpdatedAt',
    () async {
      final privateKey32 = base64Encode(List<int>.filled(32, 9));
      final fixedTime = DateTime.utc(2026, 1, 1, 12, 0, 0);
      await NetworkStore.inDirectory(dataDir).save({
        'id-1': Network(
          networkName: 'alpha',
          networkSecret: 'KEEP_ME_SECRET',
          vpnPortal: VpnPortal(
            wireguardListen: '0.0.0.0:22022',
            wireguardPrivateKey: 'KEEP_WG_KEY',
          ),
          secureMode: SecureMode(
            enabled: true,
            localPrivateKey: privateKey32,
            localPublicKey: 'PUB_KEY',
          ),
          managedCredentials: [
            ManagedCredential(
              id: 'c1',
              secret: 'KEEP_CRED_SECRET',
              expiryUnix: 1900000000,
            ),
          ],
          createdAt: fixedTime,
          updatedAt: fixedTime,
        ),
      });

      final staleOut = StringBuffer();
      final staleCode = await runYukariCli(
        [
          '--data-dir',
          dataDir,
          '--json',
          'network',
          'update',
          'alpha',
          '--mtu',
          '1300',
          '--expected-updated-at',
          '2025-01-01T00:00:00Z',
        ],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
        out: staleOut,
      );
      expect(staleCode, CliExitCode.validationError);
      expect((jsonDecode(staleOut.toString()) as Map)['code'], 'conflict');

      final okOut = StringBuffer();
      final okCode = await runYukariCli(
        [
          '--data-dir',
          dataDir,
          '--json',
          'network',
          'update',
          'alpha',
          '--mtu',
          '1300',
          '--expected-updated-at',
          fixedTime.toIso8601String(),
        ],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
        out: okOut,
      );
      expect(okCode, CliExitCode.ok);
      expect(okOut.toString(), isNot(contains('KEEP_ME_SECRET')));
      expect(okOut.toString(), isNot(contains('KEEP_WG_KEY')));
      expect(okOut.toString(), isNot(contains(privateKey32)));
      expect(okOut.toString(), isNot(contains('KEEP_CRED_SECRET')));

      final updated = (await NetworkStore.inDirectory(dataDir).load())['id-1']!;
      expect(updated.flags.mtu, 1300);
      expect(updated.networkSecret, 'KEEP_ME_SECRET');
      expect(updated.vpnPortal!.wireguardPrivateKey, 'KEEP_WG_KEY');
      expect(updated.secureMode!.localPrivateKey, privateKey32);
      expect(updated.managedCredentials.single.secret, 'KEEP_CRED_SECRET');
    },
  );

  test(
    'network delete refuses running network unless --stop is passed',
    () async {
      await NetworkStore.inDirectory(dataDir)
          .save({'id-1': Network()..networkName = 'alpha'});

      final backend = FakeCliBackend(
        rawInfos: {'id-1': sampleInstanceJson(running: true)},
      );
      final blockedCode = await runYukariCli(
        ['--data-dir', dataDir, '--json', 'network', 'delete', 'alpha'],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: backend),
        out: StringBuffer(),
      );
      expect(blockedCode, CliExitCode.validationError);
      expect(backend.stopped, isEmpty);

      final stopOut = StringBuffer();
      final okCode = await runYukariCli(
        [
          '--data-dir',
          dataDir,
          '--json',
          'network',
          'delete',
          'alpha',
          '--stop',
        ],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: backend),
        out: stopOut,
      );
      expect(okCode, CliExitCode.ok);
      expect(backend.stopped, ['id-1']);
      expect(await NetworkStore.inDirectory(dataDir).load(), isEmpty);
    },
  );

  test(
    'config import & apply reject privilegedSetting and redacted JSON',
    () async {
      final privFile = p.join(dataDir, 'priv.toml');
      await File(privFile).writeAsString('''
rpc_portal = "0.0.0.0:15888"
[network_identity]
network_name = "bad"
''');

      final privCode = await runYukariCli(
        ['--data-dir', dataDir, '--json', 'config', 'import', privFile],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
        out: StringBuffer(),
      );
      expect(privCode, CliExitCode.validationError);

      final validFile = p.join(dataDir, 'good.toml');
      await File(validFile).writeAsString('''
[network_identity]
network_name = "imported"
network_secret = "IMPORT_SECRET"
''');

      final importOut = StringBuffer();
      final importCode = await runYukariCli(
        ['--data-dir', dataDir, '--json', 'config', 'import', validFile],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
        out: importOut,
      );
      expect(importCode, CliExitCode.ok);
      expect(importOut.toString(), isNot(contains('IMPORT_SECRET')));

      final redactedJsonFile = p.join(dataDir, 'redacted.json');
      await File(redactedJsonFile).writeAsString(
        jsonEncode({'networkName': 'imported', 'hasSecret': true}),
      );

      final applyCode = await runYukariCli(
        [
          '--data-dir',
          dataDir,
          '--json',
          'config',
          'apply',
          'imported',
          redactedJsonFile,
        ],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
        out: StringBuffer(),
      );
      expect(applyCode, CliExitCode.validationError);

      final redactedSecureFile = p.join(dataDir, 'redacted-secure.json');
      await File(redactedSecureFile).writeAsString(
        jsonEncode({
          'networkName': 'imported',
          'networkSecret': 'IMPORT_SECRET',
          'secureMode': {'enabled': true, 'hasPrivateKey': true},
        }),
      );
      final secureApplyCode = await runYukariCli(
        [
          '--data-dir',
          dataDir,
          '--json',
          'config',
          'apply',
          'imported',
          redactedSecureFile,
        ],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
        out: StringBuffer(),
      );
      expect(secureApplyCode, CliExitCode.validationError);

      final secretlessTomlFile = p.join(dataDir, 'secretless.toml');
      await File(secretlessTomlFile).writeAsString('''
[network_identity]
network_name = "imported"
''');
      final secretlessApplyCode = await runYukariCli(
        [
          '--data-dir',
          dataDir,
          '--json',
          'config',
          'apply',
          'imported',
          secretlessTomlFile,
        ],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
        out: StringBuffer(),
      );
      expect(secretlessApplyCode, CliExitCode.validationError);
    },
  );

  test('create normalizes empty fields, rejects invalid id, and delete respects expectedUpdatedAt before stopping', () async {
    final blankOut = StringBuffer();
    final blankIdCode = await runYukariCli(
      [
        '--data-dir',
        dataDir,
        '--json',
        'network',
        'create',
        'net-one',
        '--id',
        '  ',
      ],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
      out: blankOut,
    );
    expect(blankIdCode, CliExitCode.validationError);

    final createOut = StringBuffer();
    final createCode = await runYukariCli(
      [
        '--data-dir',
        dataDir,
        '--json',
        'network',
        'create',
        'net-one',
        '--id',
        'id-1',
        '--hostname',
        '  ',
        '--ipv4',
        '',
      ],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
      out: createOut,
    );
    expect(createCode, CliExitCode.ok);
    final created = jsonDecode(createOut.toString()) as Map<String, Object?>;
    final config = created['config'] as Map<String, Object?>;
    expect(config['hostname'], isNull);
    expect(config['ipv4'], isNull);

    final collideCode = await runYukariCli(
      [
        '--data-dir',
        dataDir,
        '--json',
        'network',
        'create',
        'net-two',
        '--id',
        'net-one',
      ],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
      out: StringBuffer(),
    );
    expect(collideCode, CliExitCode.validationError);

    final backend = FakeCliBackend(
      rawInfos: {'id-1': sampleInstanceJson(running: true)},
    );
    final staleDeleteCode = await runYukariCli(
      [
        '--data-dir',
        dataDir,
        '--json',
        'network',
        'delete',
        'net-one',
        '--stop',
        '--expected-updated-at',
        '2000-01-01T00:00:00Z',
      ],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: backend),
      out: StringBuffer(),
    );
    expect(staleDeleteCode, CliExitCode.validationError);
    expect(backend.stopped, isEmpty);

    final updateOut = StringBuffer();
    final updateCode = await runYukariCli(
      [
        '--data-dir',
        dataDir,
        '--json',
        'network',
        'update',
        'net-one',
        '--mtu',
        '1360',
      ],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: backend),
      out: updateOut,
    );
    expect(updateCode, CliExitCode.ok);
    expect(
      (jsonDecode(updateOut.toString())
          as Map<String, Object?>)['restartRequired'],
      isTrue,
    );
  });

  test('config import/apply report parse errors, restartRequired, and offline service cleanly', () async {
    final badToml = p.join(dataDir, 'bad.toml');
    await File(badToml).writeAsString('[unclosed');

    final importBadCode = await runYukariCli(
      ['--data-dir', dataDir, '--json', 'config', 'import', badToml],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
      out: StringBuffer(),
    );
    expect(importBadCode, CliExitCode.validationError);

    await NetworkStore.inDirectory(dataDir)
        .save({'id-1': Network()..networkName = 'alpha'});

    final applyBadCode = await runYukariCli(
      ['--data-dir', dataDir, '--json', 'config', 'apply', 'alpha', badToml],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
      out: StringBuffer(),
    );
    expect(applyBadCode, CliExitCode.validationError);

    final validToml = p.join(dataDir, 'valid.toml');
    await File(validToml).writeAsString('''
[network_identity]
network_name = "alpha"
''');

    final onlineBackend = FakeCliBackend(
      rawInfos: {'id-1': sampleInstanceJson(running: true)},
    );
    final onlineOut = StringBuffer();
    final onlineCode = await runYukariCli(
      ['--data-dir', dataDir, '--json', 'config', 'apply', 'alpha', validToml],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: onlineBackend),
      out: onlineOut,
    );
    expect(onlineCode, CliExitCode.ok);
    expect(
      (jsonDecode(onlineOut.toString())
          as Map<String, Object?>)['restartRequired'],
      isTrue,
    );

    final offlineBackend = FakeCliBackend(unavailable: true);
    final offlineOut = StringBuffer();
    final offlineApplyCode = await runYukariCli(
      ['--data-dir', dataDir, '--json', 'config', 'apply', 'alpha', validToml],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: offlineBackend),
      out: offlineOut,
    );
    expect(offlineApplyCode, CliExitCode.ok);
    expect(
      (jsonDecode(offlineOut.toString())
          as Map<String, Object?>)['restartRequired'],
      isFalse,
    );

    final offlineDeleteCode = await runYukariCli(
      ['--data-dir', dataDir, '--json', 'network', 'delete', 'alpha'],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: offlineBackend),
      out: StringBuffer(),
    );
    expect(offlineDeleteCode, CliExitCode.ok);
    expect(await NetworkStore.inDirectory(dataDir).load(), isEmpty);
  });

  test('network create supports --secret-stdin and validates conflicts/empty input', () async {
    final out = StringBuffer();
    final code = await runYukariCli(
      [
        '--data-dir',
        dataDir,
        '--json',
        'network',
        'create',
        'stdin-net',
        '--secret-stdin',
      ],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
      out: out,
      readSecretStdin: () async => 'STDIN_SECRET\n',
    );
    expect(code, CliExitCode.ok);
    expect(out.toString(), isNot(contains('STDIN_SECRET')));
    final saved = (await NetworkStore.inDirectory(
      dataDir,
    ).load()).values.single;
    expect(saved.networkSecret, 'STDIN_SECRET');

    for (final empty in ['', '\n', '\r\n']) {
      final emptyCode = await runYukariCli(
        [
          '--data-dir',
          dataDir,
          '--json',
          'network',
          'create',
          'empty-stdin-$empty'.trim(),
          '--secret-stdin',
        ],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
        out: StringBuffer(),
        readSecretStdin: () async => empty,
      );
      expect(emptyCode, CliExitCode.validationError);
    }

    final conflictSecretCode = await runYukariCli(
      [
        '--data-dir',
        dataDir,
        '--json',
        'network',
        'create',
        'conflict-1',
        '--secret',
        'x',
        '--secret-stdin',
      ],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
      out: StringBuffer(),
      err: StringBuffer(),
      readSecretStdin: () async => 'y\n',
    );
    expect(conflictSecretCode, CliExitCode.usageError);

    final conflictEnvCode = await runYukariCli(
      [
        '--data-dir',
        dataDir,
        '--json',
        'network',
        'create',
        'conflict-2',
        '--secret-env',
        'MISSING_ENV',
        '--secret-stdin',
      ],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
      out: StringBuffer(),
      err: StringBuffer(),
      readSecretStdin: () async => 'y\n',
    );
    expect(conflictEnvCode, CliExitCode.usageError);
  });

  test('create and update validate listener and peer URLs', () async {
    Future<int> run(String cmd) => runYukariCli(
      ['--data-dir', dataDir, '--json', 'network', ...cmd.split(' ')],
      environmentBuilder: (dir) =>
          testEnvironment(dataDir: dir ?? dataDir, backend: FakeCliBackend()),
      out: StringBuffer(),
    );

    expect(
      await run('create ok --listener tcp://0.0.0.0:0 --peer wss://a.test/ws'),
      CliExitCode.ok,
    );
    for (final cmd in [
      'create bad --listener http://0.0.0.0:11010',
      'create bad --listener tcp://0.0.0.0',
      'create bad --listener tcp://0.0.0.0:70000',
      'create bad --peer tcp://example.com:0',
      'create bad --peer tcp://example.com',
      'create bad --peer tcp://example.com:11010#frag',
      'update ok --add-listener tcp://0.0.0.0',
      'update ok --add-peer tcp://example.com:0',
    ]) {
      expect(await run(cmd), CliExitCode.validationError, reason: cmd);
    }
  });
}
