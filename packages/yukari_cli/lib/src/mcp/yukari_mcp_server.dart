import 'dart:async';
import 'dart:convert';

import 'package:dart_mcp/server.dart';
import 'package:yukari_core/backend/backend.dart';

import '../environment.dart';
import '../errors.dart';
import 'mcp_read_tools.dart';
import 'mcp_write_tools.dart';

/// User-space MCP stdio server for Yukari.
final class YukariMcpServer extends MCPServer with ToolsSupport {
  YukariMcpServer.fromStreamChannel(
    super.channel, {
    required this.environment,
    this.allowWrite = false,
    NetworkBackend? backend,
  }) : _injectedBackend = backend,
       super.fromStreamChannel(
         implementation: Implementation(name: 'yukari-cli', version: '0.1.0'),
         instructions:
             'Read-only diagnostics and controlled lifecycle/config tools for '
             'Yukari. Secrets are always redacted.',
       );

  final YukariEnvironment environment;
  final bool allowWrite;
  final NetworkBackend? _injectedBackend;
  NetworkBackend? _ownedBackend;

  NetworkBackend get _backend =>
      _injectedBackend ??
      (_ownedBackend ??= environment.createBackend(environment.dataDir));

  @override
  FutureOr<InitializeResult> initialize(InitializeRequest request) {
    registerReadOnlyMcpTools(
      server: this,
      environment: environment,
      backend: () => _backend,
      guard: _guard,
    );
    if (allowWrite) {
      registerWriteMcpTools(
        server: this,
        environment: environment,
        backend: () => _backend,
        guard: _guard,
        isWriteAllowed: () => allowWrite,
      );
    }
    return super.initialize(request);
  }

  @override
  Future<void> shutdown() async {
    try {
      await _ownedBackend?.dispose();
    } catch (error) {
      environment.logError('MCP backend dispose failed: $error');
    }
    await super.shutdown();
  }

  Future<CallToolResult> _guard(Future<CallToolResult> Function() run) async {
    try {
      return await run();
    } catch (error) {
      environment.logError('MCP tool error: ${safeErrorMessage(error)}');
      return CallToolResult(
        isError: true,
        content: [TextContent(text: jsonEncode(errorPayload(error)))],
      );
    }
  }
}
