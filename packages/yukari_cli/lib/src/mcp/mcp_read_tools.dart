import 'dart:convert';

import 'package:dart_mcp/server.dart';
import 'package:yukari_core/backend/backend.dart';

import '../environment.dart';
import '../use_cases/config_use_case.dart';
import '../use_cases/diagnose_use_case.dart';
import '../use_cases/network_use_case.dart';
import '../use_cases/status_use_case.dart';
import 'mcp_args.dart';

typedef McpGuard = Future<CallToolResult> Function(
  Future<CallToolResult> Function(),
);

/// Registers the 4 default read-only MCP tools.
void registerReadOnlyMcpTools({
  required ToolsSupport server,
  required YukariEnvironment environment,
  required NetworkBackend Function() backend,
  required McpGuard guard,
}) {
  final readOnlyAnnotations = ToolAnnotations(
    readOnlyHint: true,
    destructiveHint: false,
    idempotentHint: true,
  );

  server.registerTool(
    Tool(
      name: 'yukari_get_status',
      description:
          'Return Yukari background service reachability, version, and a '
          'summary of all saved networks.',
      annotations: readOnlyAnnotations,
      inputSchema: Schema.object(),
    ),
    (_) => guard(() async {
      final status = await getStatus(environment, backend: backend());
      return CallToolResult(
        isError: !status.reachable,
        content: [TextContent(text: jsonEncode(status.toJson()))],
      );
    }),
  );

  server.registerTool(
    Tool(
      name: 'yukari_inspect_network',
      description:
          'Inspect a saved Yukari network by ID or unique name, returning '
          'redacted config, peers, routes, and recent events.',
      annotations: readOnlyAnnotations,
      inputSchema: Schema.object(
        properties: {
          'network': Schema.string(
            description: 'Saved network ID or unique networkName.',
            minLength: 1,
          ),
          'includeEvents': Schema.bool(
            description: 'Whether to include recent instance events.',
          ),
          'maxEvents': Schema.int(
            description: 'Maximum number of recent events (0..100).',
            minimum: 0,
            maximum: 100,
          ),
        },
        required: const ['network'],
      ),
    ),
    (request) => guard(() async {
      final args = request.arguments ?? const <String, Object?>{};
      final query = requireNonEmptyString(args['network'], 'network');
      final includeEvents = optionalBool(
        args['includeEvents'],
        'includeEvents',
        defaultValue: true,
      );
      final maxEvents = optionalInt(
        args['maxEvents'],
        'maxEvents',
        defaultValue: 20,
        min: 0,
        max: 100,
      );
      final view = await inspectNetwork(
        environment,
        query,
        backend: backend(),
        includeEvents: includeEvents,
        maxEvents: maxEvents,
      );
      return CallToolResult(
        content: [TextContent(text: jsonEncode(view.toJson()))],
      );
    }),
  );

  server.registerTool(
    Tool(
      name: 'yukari_diagnose_connectivity',
      description:
          'Diagnose service connectivity, port conflicts, privileged '
          'settings policy, failed instances, relay ratio, and optional STUN.',
      annotations: readOnlyAnnotations,
      inputSchema: Schema.object(
        properties: {
          'network': Schema.string(
            description: 'Optional network ID or unique networkName.',
            minLength: 1,
          ),
          'probeNat': Schema.bool(
            description: 'Run a live external STUN NAT probe (default false).',
          ),
        },
      ),
    ),
    (request) => guard(() async {
      final args = request.arguments ?? const <String, Object?>{};
      final rawNetwork = args['network'];
      final networkQuery = rawNetwork == null
          ? null
          : requireNonEmptyString(rawNetwork, 'network');
      final probeNat = optionalBool(
        args['probeNat'],
        'probeNat',
        defaultValue: false,
      );
      final report = await diagnoseConnectivity(
        environment,
        networkQuery: networkQuery,
        probeNat: probeNat,
        backend: backend(),
      );
      return CallToolResult(
        isError: !report.serviceReachable,
        content: [TextContent(text: jsonEncode(report.toJson()))],
      );
    }),
  );

  server.registerTool(
    Tool(
      name: 'yukari_validate_config',
      description:
          'Validate EasyTier TOML or Yukari JSON configuration syntax, '
          'fields, port conflicts, and security policy.',
      annotations: readOnlyAnnotations,
      inputSchema: Schema.object(
        properties: {
          'format': Schema.string(
            description: 'Configuration format: "toml" or "json".',
            enumValues: const ['toml', 'json'],
          ),
          'content': Schema.string(
            description: 'Raw configuration text to validate.',
          ),
          'targetNetwork': Schema.string(
            description:
                'Optional existing network ID/name to exclude from port '
                'conflict checks.',
          ),
        },
        required: const ['format', 'content'],
      ),
    ),
    (request) => guard(() async {
      final args = request.arguments ?? const <String, Object?>{};
      final format = requireNonEmptyString(args['format'], 'format');
      final content = requireString(args['content'], 'content');
      final target = optionalString(args['targetNetwork'], 'targetNetwork');
      final result = await validateConfigContent(
        environment,
        format: format,
        content: content,
        targetNetwork: target,
      );
      return CallToolResult(
        isError: !result.valid,
        content: [TextContent(text: jsonEncode(result.toJson()))],
      );
    }),
  );
}
