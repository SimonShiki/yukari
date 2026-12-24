import 'dart:async';
import 'dart:convert';

import 'package:dart_mcp/client.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:test/test.dart';
import 'package:yukari_cli/src/cli/runner.dart';
import 'package:yukari_cli/src/errors.dart';
import 'package:yukari_cli/src/mcp/yukari_mcp_server.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/storage/network_store.dart';

import 'test_support.dart';

void main() {
  final privateKey32 = base64Encode(List<int>.filled(32, 42));
  const sentinels = [
    'SENTINEL_NET_SECRET_XYZ',
    'SENTINEL_WG_PRIV_KEY_XYZ',
    'SENTINEL_CRED_SECRET_XYZ',
    'SENTINEL_ACL_GROUP_SECRET_XYZ',
  ];

  late String dataDir;
  late Network secretNet;

  setUp(() async {
    dataDir = createTempDataDir();
    secretNet = Network()
      ..networkName = 'vault-net'
      ..networkSecret = sentinels[0]
      ..vpnPortal = VpnPortal(
        wireguardListen: '0.0.0.0:22022',
        wireguardPrivateKey: sentinels[1],
      )
      ..secureMode = SecureMode(
        enabled: true,
        localPrivateKey: privateKey32,
        localPublicKey: 'PUBLIC_KEY_VISIBLE',
      )
      ..managedCredentials = [
        ManagedCredential(
          id: 'cred-alpha',
          secret: sentinels[2],
          expiryUnix: 1900000000,
        ),
      ]
      ..acl = AclConfig(
        group: AclGroupInfo(
          declares: [
            AclGroupIdentity(groupName: 'ops', groupSecret: sentinels[3]),
          ],
          members: ['ops'],
        ),
      );
    await NetworkStore.inDirectory(dataDir).save({'net-1': secretNet});
  });

  void assertNoSecrets(String text, {required String reason}) {
    for (final s in [...sentinels, privateKey32]) {
      expect(text, isNot(contains(s)), reason: '$reason leaked secret');
    }
  }

  test('CLI commands redact secrets in both human and --json modes', () async {
    final commands = [
      ['status'],
      ['status', '--json'],
      ['network', 'list'],
      ['network', 'list', '--json'],
      ['network', 'inspect', 'net-1'],
      ['network', 'inspect', 'net-1', '--json'],
      ['network', 'peers', 'net-1', '--json'],
      ['config', 'validate', 'net-1', '--json'],
      ['config', 'export', 'net-1'],
      ['config', 'export', 'net-1', '--format', 'json'],
      ['diagnose', '--json'],
    ];

    for (final args in commands) {
      final out = StringBuffer();
      final err = StringBuffer();
      final backend = FakeCliBackend(rawInfos: {'net-1': sampleInstanceJson()});
      final code = await runYukariCli(
        ['--data-dir', dataDir, ...args],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: backend),
        out: out,
        err: err,
      );
      expect(code, CliExitCode.ok, reason: args.join(' '));
      assertNoSecrets('$out\n$err', reason: args.join(' '));
    }
  });

  test(
    'config export --include-secrets preserves secrets only when requested',
    () async {
      final tomlOut = StringBuffer();
      final jsonOut = StringBuffer();
      final backend = FakeCliBackend();

      await runYukariCli(
        [
          '--data-dir',
          dataDir,
          'config',
          'export',
          'net-1',
          '--include-secrets',
        ],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: backend),
        out: tomlOut,
      );
      await runYukariCli(
        [
          '--data-dir',
          dataDir,
          'config',
          'export',
          'net-1',
          '--format',
          'json',
          '--include-secrets',
        ],
        environmentBuilder: (dir) =>
            testEnvironment(dataDir: dir ?? dataDir, backend: backend),
        out: jsonOut,
      );

      for (final s in [...sentinels, privateKey32]) {
        expect(tomlOut.toString(), contains(s));
        expect(jsonOut.toString(), contains(s));
      }
    },
  );

  test('MCP tools redact all 4 secret types', () async {
    final c2s = StreamController<String>();
    final s2c = StreamController<String>();
    final serverChannel = StreamChannel(c2s.stream, s2c.sink);
    final clientChannel = StreamChannel(s2c.stream, c2s.sink);

    final backend = FakeCliBackend(rawInfos: {'net-1': sampleInstanceJson()});
    final server = YukariMcpServer.fromStreamChannel(
      serverChannel,
      environment: testEnvironment(dataDir: dataDir, backend: backend),
    );
    final client = MCPClient(Implementation(name: 'test-client', version: '1'));
    final conn = client.connectServer(clientChannel);
    addTearDown(() async {
      await conn.shutdown();
      await server.shutdown();
    });

    await conn.initialize(
      InitializeRequest(
        protocolVersion: ProtocolVersion.latestSupported,
        capabilities: client.capabilities,
        clientInfo: client.implementation,
      ),
    );
    conn.notifyInitialized();

    final statusRes = await conn.callTool(
      CallToolRequest(name: 'yukari_get_status'),
    );
    final inspectRes = await conn.callTool(
      CallToolRequest(
        name: 'yukari_inspect_network',
        arguments: {'network': 'vault-net'},
      ),
    );
    final diagRes = await conn.callTool(
      CallToolRequest(name: 'yukari_diagnose_connectivity'),
    );

    for (final res in [statusRes, inspectRes, diagRes]) {
      final text = res.content.map((c) => (c as TextContent).text).join('\n');
      assertNoSecrets(text, reason: 'MCP tool result');
    }
  });
}
