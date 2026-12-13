import 'dart:convert';

import 'package:dart_mcp/server.dart';
import 'package:yukari_core/backend/backend.dart';

import '../environment.dart';
import '../errors.dart';
import '../use_cases/config_write_use_case.dart';
import '../use_cases/network_use_case.dart';
import '../use_cases/network_validation_helper.dart';
import 'mcp_args.dart';
import 'mcp_read_tools.dart';

/// Registers the V2 write tools (only invoked when `--allow-write` is set).
void registerWriteMcpTools({
  required ToolsSupport server,
  required YukariEnvironment environment,
  required NetworkBackend Function() backend,
  required McpGuard guard,
  required bool Function() isWriteAllowed,
}) {
  void assertWriteAllowed() {
    if (!isWriteAllowed()) {
      throw const ConfigInputException(
        'Write tools are disabled; restart with --allow-write.',
      );
    }
  }

  server.registerTool(
    Tool(
      name: 'yukari_set_network_state',
      description:
          'Start, stop, or restart a saved Yukari network (requires '
          '--allow-write).',
      annotations: ToolAnnotations(
        readOnlyHint: false,
        destructiveHint: false,
        idempotentHint: false,
      ),
      inputSchema: Schema.object(
        properties: {
          'network': Schema.string(
            description: 'Saved network ID or unique networkName.',
            minLength: 1,
          ),
          'action': Schema.string(
            description: 'Lifecycle action: "start", "stop", or "restart".',
            enumValues: const ['start', 'stop', 'restart'],
          ),
        },
        required: const ['network', 'action'],
      ),
    ),
    (request) => guard(() async {
      assertWriteAllowed();
      final args = request.arguments ?? const <String, Object?>{};
      final query = requireNonEmptyString(args['network'], 'network');
      final action = requireNonEmptyString(args['action'], 'action');

      final Map<String, Object?> payload;
      switch (action) {
        case 'start':
          final resolved = await startNetwork(
            environment,
            query,
            backend: backend(),
          );
          payload = {
            'ok': true,
            'action': 'start',
            'id': resolved.id,
            'networkName': resolved.network.networkName,
          };
        case 'stop':
          final stopped = await stopNetworks(
            environment,
            queries: [query],
            backend: backend(),
          );
          payload = {'ok': true, 'action': 'stop', 'stoppedIds': stopped};
        case 'restart':
          final resolved = await restartNetwork(
            environment,
            query,
            backend: backend(),
          );
          payload = {
            'ok': true,
            'action': 'restart',
            'id': resolved.id,
            'networkName': resolved.network.networkName,
          };
        default:
          throw ConfigInputException(
            'Unsupported action "$action"; expected start, stop, or restart.',
          );
      }
      return CallToolResult(
        content: [TextContent(text: jsonEncode(payload))],
      );
    }),
  );

  server.registerTool(
    Tool(
      name: 'yukari_create_network',
      description:
          'Create a new saved network from structured fields or import a '
          'TOML/JSON config.',
      annotations: ToolAnnotations(
        readOnlyHint: false,
        destructiveHint: false,
        idempotentHint: false,
      ),
      inputSchema: Schema.object(
        properties: {
          'networkName': Schema.string(minLength: 1),
          'id': Schema.string(minLength: 1),
          'hostname': Schema.string(),
          'ipv4': Schema.string(),
          'dhcp': Schema.bool(),
          'peers': Schema.list(items: Schema.string()),
          'listeners': Schema.list(items: Schema.string()),
          'autoStart': Schema.bool(),
          'secret': Schema.string(),
          'format': Schema.string(enumValues: const ['toml', 'json']),
          'content': Schema.string(),
        },
      ),
    ),
    (request) => guard(() async {
      assertWriteAllowed();
      final args = request.arguments ?? const <String, Object?>{};
      final format = optionalString(args['format'], 'format');
      final content = optionalString(args['content'], 'content');
      final NetworkMutationResult res;
      if (format != null || content != null) {
        if (format == null || content == null) {
          throw const ConfigInputException(
            'Both "format" and "content" must be provided together.',
          );
        }
        const structuredOnly = [
          'hostname',
          'ipv4',
          'dhcp',
          'peers',
          'listeners',
          'secret',
        ];
        final conflicts = [
          for (final key in structuredOnly)
            if (args[key] != null) key,
        ];
        if (conflicts.isNotEmpty) {
          throw ConfigInputException(
            'Cannot combine "format"/"content" with structured fields: '
            '${conflicts.join(', ')}.',
          );
        }
        res = await importNetworkConfig(
          environment,
          format: format,
          content: content,
          id: optionalString(args['id'], 'id'),
          nameOverride: optionalString(args['networkName'], 'networkName'),
          autoStart: optionalNullableBool(args['autoStart'], 'autoStart'),
        );
      } else {
        final name = requireNonEmptyString(args['networkName'], 'networkName');
        res = await createNetwork(
          environment,
          networkName: name,
          id: optionalString(args['id'], 'id'),
          hostname: optionalString(args['hostname'], 'hostname'),
          ipv4: optionalString(args['ipv4'], 'ipv4'),
          dhcp: optionalBool(args['dhcp'], 'dhcp', defaultValue: true),
          peers: optionalStringList(args['peers'], 'peers'),
          listeners: args['listeners'] == null
              ? null
              : optionalStringList(args['listeners'], 'listeners'),
          autoStart: optionalBool(
            args['autoStart'],
            'autoStart',
            defaultValue: false,
          ),
          secret: optionalString(args['secret'], 'secret'),
        );
      }
      return CallToolResult(
        content: [TextContent(text: jsonEncode(res.toJson()))],
      );
    }),
  );

  server.registerTool(
    Tool(
      name: 'yukari_update_network',
      description:
          'Patch fields of an existing saved network without overwriting '
          'stored secrets.',
      annotations: ToolAnnotations(
        readOnlyHint: false,
        destructiveHint: false,
        idempotentHint: false,
      ),
      inputSchema: Schema.object(
        properties: {
          'network': Schema.string(minLength: 1),
          'networkName': Schema.string(minLength: 1),
          'hostname': Schema.string(),
          'ipv4': Schema.string(),
          'dhcp': Schema.bool(),
          'autoStart': Schema.bool(),
          'addPeers': Schema.list(items: Schema.string()),
          'removePeers': Schema.list(items: Schema.string()),
          'addListeners': Schema.list(items: Schema.string()),
          'removeListeners': Schema.list(items: Schema.string()),
          'mtu': Schema.int(minimum: 576, maximum: 65535),
          'latencyFirst': Schema.bool(),
          'disableP2p': Schema.bool(),
          'acceptDns': Schema.bool(),
          'expectedUpdatedAt': Schema.string(),
        },
        required: const ['network'],
      ),
    ),
    (request) => guard(() async {
      assertWriteAllowed();
      final args = request.arguments ?? const <String, Object?>{};
      final query = requireNonEmptyString(args['network'], 'network');
      final res = await updateNetwork(
        environment,
        query,
        networkName: optionalString(args['networkName'], 'networkName'),
        hostname: optionalString(args['hostname'], 'hostname'),
        ipv4: optionalString(args['ipv4'], 'ipv4'),
        dhcp: optionalNullableBool(args['dhcp'], 'dhcp'),
        autoStart: optionalNullableBool(args['autoStart'], 'autoStart'),
        addPeers: optionalStringList(args['addPeers'], 'addPeers'),
        removePeers: optionalStringList(args['removePeers'], 'removePeers'),
        addListeners: optionalStringList(args['addListeners'], 'addListeners'),
        removeListeners: optionalStringList(
          args['removeListeners'],
          'removeListeners',
        ),
        mtu: optionalNullableInt(args['mtu'], 'mtu', min: 576, max: 65535),
        latencyFirst: optionalNullableBool(
          args['latencyFirst'],
          'latencyFirst',
        ),
        disableP2p: optionalNullableBool(args['disableP2p'], 'disableP2p'),
        acceptDns: optionalNullableBool(args['acceptDns'], 'acceptDns'),
        expectedUpdatedAt: parseExpectedUpdatedAt(
          optionalString(args['expectedUpdatedAt'], 'expectedUpdatedAt'),
        ),
        backend: backend(),
      );
      return CallToolResult(
        content: [TextContent(text: jsonEncode(res.toJson()))],
      );
    }),
  );

  server.registerTool(
    Tool(
      name: 'yukari_delete_network',
      description: 'Delete a saved network from networks.json.',
      annotations: ToolAnnotations(
        readOnlyHint: false,
        destructiveHint: true,
        idempotentHint: false,
      ),
      inputSchema: Schema.object(
        properties: {
          'network': Schema.string(minLength: 1),
          'stopIfRunning': Schema.bool(),
          'expectedUpdatedAt': Schema.string(),
        },
        required: const ['network'],
      ),
    ),
    (request) => guard(() async {
      assertWriteAllowed();
      final args = request.arguments ?? const <String, Object?>{};
      final query = requireNonEmptyString(args['network'], 'network');
      final res = await deleteNetwork(
        environment,
        query,
        stopIfRunning: optionalBool(
          args['stopIfRunning'],
          'stopIfRunning',
          defaultValue: false,
        ),
        expectedUpdatedAt: parseExpectedUpdatedAt(
          optionalString(args['expectedUpdatedAt'], 'expectedUpdatedAt'),
        ),
        backend: backend(),
      );
      return CallToolResult(
        content: [
          TextContent(
            text: jsonEncode({
              'ok': true,
              'action': 'delete',
              'id': res.id,
              'networkName': res.networkName,
              'stoppedBeforeDelete': res.stoppedBeforeDelete,
            }),
          ),
        ],
      );
    }),
  );
}
