import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_mcp/client.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:test/test.dart';
import 'package:yukari_cli/src/mcp/yukari_mcp_server.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/storage/network_store.dart';

import 'test_support.dart';

Future<(MCPClient, ServerConnection, YukariMcpServer)> _connect({
  required String dataDir,
  required FakeCliBackend backend,
  bool allowWrite = false,
}) async {
  final c2s = StreamController<String>();
  final s2c = StreamController<String>();
  final server = YukariMcpServer.fromStreamChannel(
    StreamChannel(c2s.stream, s2c.sink),
    environment: testEnvironment(dataDir: dataDir, backend: backend),
    allowWrite: allowWrite,
  );
  final client = MCPClient(Implementation(name: 'test-client', version: '1'));
  final conn = client.connectServer(StreamChannel(s2c.stream, c2s.sink));
  await conn.initialize(
    InitializeRequest(
      protocolVersion: ProtocolVersion.latestSupported,
      capabilities: client.capabilities,
      clientInfo: client.implementation,
    ),
  );
  conn.notifyInitialized();
  return (client, conn, server);
}

void main() {
  late String dataDir;

  setUp(() async {
    dataDir = createTempDataDir();
    await NetworkStore.inDirectory(dataDir).save({
      'id-a': Network()..networkName = 'alpha',
      'id-priv': Network()
        ..networkName = 'priv'
        ..credentialFile = '/etc/passwd',
    });
  });

  test(
    'default mode exposes 4 read-only tools and rejects write tool calls',
    () async {
      final backend = FakeCliBackend(rawInfos: {'id-a': sampleInstanceJson()});
      final (_, conn, server) = await _connect(
        dataDir: dataDir,
        backend: backend,
      );
      addTearDown(() async {
        await conn.shutdown();
        await server.shutdown();
      });

      final tools = (await conn.listTools()).tools;
      expect(tools.map((t) => t.name).toSet(), {
        'yukari_get_status',
        'yukari_inspect_network',
        'yukari_diagnose_connectivity',
        'yukari_validate_config',
      });
      for (final tool in tools) {
        expect(tool.toolAnnotations?.readOnlyHint, isTrue);
        expect(tool.toolAnnotations?.destructiveHint, isFalse);
        expect(tool.toolAnnotations?.idempotentHint, isTrue);
      }

      for (final writeTool in [
        ('yukari_set_network_state', {'network': 'alpha', 'action': 'start'}),
        ('yukari_create_network', {'networkName': 'new-net'}),
        ('yukari_update_network', {'network': 'alpha', 'mtu': 1300}),
        ('yukari_delete_network', {'network': 'alpha'}),
      ]) {
        final deniedRes = await conn.callTool(
          CallToolRequest(name: writeTool.$1, arguments: writeTool.$2),
        );
        expect(deniedRes.isError, isTrue, reason: writeTool.$1);
      }
      expect(backend.started, isEmpty);
    },
  );

  test(
    '--allow-write exposes 8 tools, enforces policy, and runs V2 CRUD',
    () async {
      final backend = FakeCliBackend(rawInfos: {'id-a': sampleInstanceJson()});
      final (_, conn, server) = await _connect(
        dataDir: dataDir,
        backend: backend,
        allowWrite: true,
      );
      addTearDown(() async {
        await conn.shutdown();
        await server.shutdown();
      });

      final tools = (await conn.listTools()).tools;
      expect(tools.map((t) => t.name).toSet(), {
        'yukari_get_status',
        'yukari_inspect_network',
        'yukari_diagnose_connectivity',
        'yukari_validate_config',
        'yukari_set_network_state',
        'yukari_create_network',
        'yukari_update_network',
        'yukari_delete_network',
      });
      final deleteTool = tools.singleWhere(
        (t) => t.name == 'yukari_delete_network',
      );
      expect(deleteTool.toolAnnotations?.destructiveHint, isTrue);

      final startRes = await conn.callTool(
        CallToolRequest(
          name: 'yukari_set_network_state',
          arguments: {'network': 'alpha', 'action': 'start'},
        ),
      );
      expect(startRes.isError, isNot(true));
      expect(backend.started.keys, ['id-a']);

      final privRes = await conn.callTool(
        CallToolRequest(
          name: 'yukari_set_network_state',
          arguments: {'network': 'priv', 'action': 'start'},
        ),
      );
      expect(privRes.isError, isTrue);
      expect(backend.started.containsKey('id-priv'), isFalse);

      final createRes = await conn.callTool(
        CallToolRequest(
          name: 'yukari_create_network',
          arguments: {
            'networkName': 'mcp-created',
            'secret': 'MCP_SECRET_HIDDEN',
          },
        ),
      );
      expect(createRes.isError, isNot(true));
      final createdText = (createRes.content.single as TextContent).text;
      expect(createdText, isNot(contains('MCP_SECRET_HIDDEN')));
      final createdJson = jsonDecode(createdText) as Map<String, Object?>;
      final updatedAt = createdJson['updatedAt'] as String;

      final updateRes = await conn.callTool(
        CallToolRequest(
          name: 'yukari_update_network',
          arguments: {
            'network': 'mcp-created',
            'mtu': 1320,
            'expectedUpdatedAt': updatedAt,
          },
        ),
      );
      expect(updateRes.isError, isNot(true));
      expect(
        (updateRes.content.single as TextContent).text,
        isNot(contains('MCP_SECRET_HIDDEN')),
      );

      final deleteRes = await conn.callTool(
        CallToolRequest(
          name: 'yukari_delete_network',
          arguments: {'network': 'mcp-created'},
        ),
      );
      expect(deleteRes.isError, isNot(true));

      final mixedCreateRes = await conn.callTool(
        CallToolRequest(
          name: 'yukari_create_network',
          arguments: {
            'format': 'toml',
            'content': '[network_identity]\nnetwork_name = "mixed"',
            'hostname': 'conflicts-with-content',
          },
        ),
      );
      expect(mixedCreateRes.isError, isTrue);
    },
  );

  test(
    'offline service, invalid args, and policy validation return isError',
    () async {
      final backend = FakeCliBackend(unavailable: true);
      final (_, conn, server) = await _connect(
        dataDir: dataDir,
        backend: backend,
      );
      addTearDown(() async {
        await conn.shutdown();
        await server.shutdown();
      });

      final statusRes = await conn.callTool(
        CallToolRequest(name: 'yukari_get_status'),
      );
      expect(statusRes.isError, isTrue);

      final badRangeRes = await conn.callTool(
        CallToolRequest(
          name: 'yukari_inspect_network',
          arguments: {'network': 'alpha', 'maxEvents': 101},
        ),
      );
      expect(badRangeRes.isError, isTrue);

      final policyRes = await conn.callTool(
        CallToolRequest(
          name: 'yukari_validate_config',
          arguments: {
            'format': 'toml',
            'content': 'rpc_portal = "0.0.0.0:15888"',
          },
        ),
      );
      expect(policyRes.isError, isTrue);
      final decoded = jsonDecode(
        (policyRes.content.single as TextContent).text,
      ) as Map<String, Object?>;
      expect(decoded['policyAllowed'], isFalse);
    },
  );

  test('subprocess stdio emits only valid JSON-RPC frames on stdout', () async {
    final process = await Process.start('dart', [
      'bin/yukari_cli.dart',
      'mcp',
      '--data-dir',
      dataDir,
    ], workingDirectory: Directory.current.path);
    addTearDown(() => process.kill());

    final lines = <String>[];
    final sub = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(lines.add);
    addTearDown(sub.cancel);

    process.stdin.writeln(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {
          'protocolVersion': ProtocolVersion.latestSupported.versionString,
          'capabilities': <String, Object?>{},
          'clientInfo': {'name': 'stdio-test', 'version': '1.0'},
        },
      }),
    );
    process.stdin.writeln(
      jsonEncode({'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
    );
    process.stdin.writeln(
      jsonEncode({'jsonrpc': '2.0', 'id': 2, 'method': 'tools/list'}),
    );
    await process.stdin.flush();

    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (lines.length < 2 && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    await process.stdin.close();
    final exitCode = await process.exitCode;
    expect(exitCode, 0);
    expect(lines, hasLength(2));
    for (final line in lines) {
      final msg = jsonDecode(line) as Map<String, Object?>;
      expect(msg['jsonrpc'], '2.0');
    }
    final listResult =
        (jsonDecode(lines[1]) as Map<String, Object?>)['result']
            as Map<String, Object?>;
    expect((listResult['tools'] as List), hasLength(4));
  });
}
