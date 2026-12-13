import 'package:uuid/uuid.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/backend/service_backend.dart';
import 'package:yukari_core/diagnostics/listener_conflicts.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/storage/network_store.dart';
import 'package:yukari_core/views/network_resolver.dart';
import 'package:yukari_core/views/redacted_network.dart';

import '../environment.dart';
import '../errors.dart';
import 'network_validation_helper.dart';

const _uuid = Uuid();

/// Redacted result returned by all V2 configuration write operations.
final class NetworkMutationResult {
  const NetworkMutationResult({
    required this.id,
    required this.action,
    required this.network,
    this.restartRequired = false,
  });

  final String id;
  final String action;
  final Network network;
  final bool restartRequired;

  Map<String, Object?> toJson() => {
    'ok': true,
    'action': action,
    'id': id,
    'networkName': network.networkName,
    'autoStart': network.autoStart,
    'hasSecret':
        network.networkSecret != null && network.networkSecret!.isNotEmpty,
    'createdAt': network.createdAt.toUtc().toIso8601String(),
    'updatedAt': network.updatedAt.toUtc().toIso8601String(),
    'restartRequired': restartRequired,
    'config': redactNetworkJson(network),
  };
}

/// Creates a new saved network under `NetworkStore.mutate`.
Future<NetworkMutationResult> createNetwork(
  YukariEnvironment env, {
  required String networkName,
  String? id,
  String? hostname,
  String? ipv4,
  bool dhcp = true,
  List<String> peers = const [],
  List<String>? listeners,
  bool autoStart = false,
  String? secret,
}) async {
  final result = await env.writableStore().mutate((current) {
    final targetId = _resolveNewId(current, id);
    final now = DateTime.now().toUtc();
    final trimmedHostname = hostname?.trim();
    final trimmedIpv4 = ipv4?.trim();
    final network = Network(
      networkName: networkName.trim(),
      networkSecret: secret,
      hostname: (trimmedHostname == null || trimmedHostname.isEmpty)
          ? null
          : trimmedHostname,
      ipv4: (trimmedIpv4 == null || trimmedIpv4.isEmpty) ? null : trimmedIpv4,
      dhcp: dhcp,
      nodes: [for (final raw in peers) _parseNode(raw)],
      listeners: listeners == null
          ? defaultListeners(current.values)
          : [for (final raw in listeners) _parseListener(raw)],
      autoStart: autoStart,
      createdAt: now,
      updatedAt: now,
    );
    _assertValid(
      network,
      networkId: targetId,
      otherNetworks: current,
    );
    current[targetId] = network;
    return NetworkMutationResult(id: targetId, action: 'create', network: network);
  });
  return result.value;
}

/// Imports a TOML or full JSON config as a new saved network.
Future<NetworkMutationResult> importNetworkConfig(
  YukariEnvironment env, {
  required String format,
  required String content,
  String? id,
  String? nameOverride,
  bool? autoStart,
}) async {
  final Network parsed;
  try {
    parsed = parseConfigInput(
      format: format,
      content: content,
      allowRedactedJson: false,
    );
  } on ConfigInputException {
    rethrow;
  } catch (error) {
    throw ConfigInputException('Failed to parse $format: ${safeErrorMessage(error)}');
  }
  if (format.trim().toLowerCase() == 'toml') {
    assertTomlDoesNotStripSecrets(parsed, null);
  }

  if (nameOverride != null) parsed.networkName = nameOverride.trim();
  if (autoStart != null) parsed.autoStart = autoStart;

  final result = await env.writableStore().mutate((current) {
    final targetId = _resolveNewId(current, id);
    final now = DateTime.now().toUtc();
    parsed
      ..createdAt = now
      ..updatedAt = now;
    _assertValid(
      parsed,
      networkId: targetId,
      otherNetworks: current,
    );
    current[targetId] = parsed;
    return NetworkMutationResult(id: targetId, action: 'import', network: parsed);
  });
  return result.value;
}

/// Replaces an existing network's configuration from TOML or full JSON.
Future<NetworkMutationResult> applyNetworkConfig(
  YukariEnvironment env,
  String query, {
  required String format,
  required String content,
  DateTime? expectedUpdatedAt,
  NetworkBackend? backend,
}) async {
  final Network parsed;
  try {
    parsed = parseConfigInput(
      format: format,
      content: content,
      allowRedactedJson: false,
    );
  } on ConfigInputException {
    rethrow;
  } catch (error) {
    throw ConfigInputException('Failed to parse $format: ${safeErrorMessage(error)}');
  }

  final isToml = format.trim().toLowerCase() == 'toml';
  final result = await env.writableStore().mutate((current) {
    final resolved = resolveNetwork(current, query);
    _checkConcurrency(resolved, expectedUpdatedAt);
    if (isToml) {
      assertTomlDoesNotStripSecrets(parsed, resolved.network);
    }
    parsed
      ..createdAt = resolved.network.createdAt
      ..updatedAt = DateTime.now().toUtc();
    if (isToml) {
      parsed.autoStart = resolved.network.autoStart;
    }
    _assertValid(
      parsed,
      networkId: resolved.id,
      otherNetworks: current,
    );
    current[resolved.id] = parsed;
    return NetworkMutationResult(
      id: resolved.id,
      action: 'apply',
      network: parsed,
    );
  });
  final saved = result.value;
  final restartRequired = await _isNetworkRunning(
    env,
    saved.id,
    saved.network,
    backend: backend,
  );
  return NetworkMutationResult(
    id: saved.id,
    action: saved.action,
    network: saved.network,
    restartRequired: restartRequired,
  );
}

/// Applies a partial, secret-preserving update to a saved network.
Future<NetworkMutationResult> updateNetwork(
  YukariEnvironment env,
  String query, {
  String? networkName,
  String? hostname,
  String? ipv4,
  bool? dhcp,
  bool? autoStart,
  List<String> addPeers = const [],
  List<String> removePeers = const [],
  List<String> addListeners = const [],
  List<String> removeListeners = const [],
  int? mtu,
  bool? latencyFirst,
  bool? disableP2p,
  bool? acceptDns,
  DateTime? expectedUpdatedAt,
  NetworkBackend? backend,
}) async {
  final result = await env.writableStore().mutate((current) {
    final resolved = resolveNetwork(current, query);
    _checkConcurrency(resolved, expectedUpdatedAt);
    final updated = resolved.network.copy();

    if (networkName != null) updated.networkName = networkName.trim();
    if (hostname != null) {
      final h = hostname.trim();
      updated.hostname = h.isEmpty ? null : h;
    }
    if (ipv4 != null) {
      final ip = ipv4.trim();
      updated.ipv4 = ip.isEmpty ? null : ip;
    }
    if (dhcp != null) updated.dhcp = dhcp;
    if (autoStart != null) updated.autoStart = autoStart;

    for (final raw in removePeers) {
      final target = raw.trim();
      updated.nodes.removeWhere(
        (n) => n.url.toString() == target || n.name == target,
      );
    }
    for (final raw in addPeers) {
      final node = _parseNode(raw);
      if (!updated.nodes.any((n) => sameNode(n, node))) {
        updated.nodes.add(node);
      }
    }

    for (final raw in removeListeners) {
      final target = raw.trim();
      updated.listeners.removeWhere((u) => u == target);
    }
    for (final raw in addListeners) {
      final uri = _parseListener(raw);
      if (!updated.listeners.contains(uri)) {
        updated.listeners.add(uri);
      }
    }

    if (mtu != null) updated.flags.mtu = mtu;
    if (latencyFirst != null) updated.flags.latencyFirst = latencyFirst;
    if (disableP2p != null) updated.flags.disableP2p = disableP2p;
    if (acceptDns != null) updated.flags.acceptDns = acceptDns;

    updated.updatedAt = DateTime.now().toUtc();
    _assertValid(
      updated,
      networkId: resolved.id,
      otherNetworks: current,
    );
    current[resolved.id] = updated;
    return NetworkMutationResult(
      id: resolved.id,
      action: 'update',
      network: updated,
    );
  });
  final saved = result.value;
  final restartRequired = await _isNetworkRunning(
    env,
    saved.id,
    saved.network,
    backend: backend,
  );
  return NetworkMutationResult(
    id: saved.id,
    action: saved.action,
    network: saved.network,
    restartRequired: restartRequired,
  );
}

Future<({String id, String networkName, bool stoppedBeforeDelete})>
deleteNetwork(
  YukariEnvironment env,
  String query, {
  bool stopIfRunning = false,
  DateTime? expectedUpdatedAt,
  NetworkBackend? backend,
}) async {
  final result = await env.writableStore().mutate((current) async {
    final resolved = resolveNetwork(current, query);
    _checkConcurrency(resolved, expectedUpdatedAt);

    var stoppedBeforeDelete = false;
    Future<void> ensureNotRunning(NetworkBackend activeBackend) async {
      try {
        final instances = await activeBackend.collect({
          resolved.id: resolved.network,
        });
        final instance = instances[resolved.id];
        if (instance != null && instance.status != InstanceStatus.stopped) {
          if (!stopIfRunning) {
            throw ConfigInputException(
              'Network "${resolved.network.networkName}" (${resolved.id}) is '
              'currently ${instance.status.name}; stop it first or pass '
              '--stop / stopIfRunning: true.',
            );
          }
          await activeBackend.stop([resolved.id]);
          stoppedBeforeDelete = true;
        }
      } on ServiceUnavailableException {
        // Service is offline, so no instance is running via IPC.
      }
    }

    if (backend != null) {
      await ensureNotRunning(backend);
    } else {
      await env.withBackend(ensureNotRunning);
    }

    current.remove(resolved.id);
    return (
      id: resolved.id,
      networkName: resolved.network.networkName,
      stoppedBeforeDelete: stoppedBeforeDelete,
    );
  });
  return result.value;
}

Future<bool> _isNetworkRunning(
  YukariEnvironment env,
  String id,
  Network network, {
  NetworkBackend? backend,
}) async {
  try {
    Future<bool> check(NetworkBackend activeBackend) async {
      final instances = await activeBackend.collect({id: network});
      final instance = instances[id];
      return instance != null && instance.status != InstanceStatus.stopped;
    }

    return backend != null ? await check(backend) : await env.withBackend(check);
  } on ServiceUnavailableException {
    return false;
  }
}

String _resolveNewId(Map<String, Network> current, String? id) {
  if (id == null) return _uuid.v4();
  final candidate = id.trim();
  if (candidate.isEmpty) {
    throw const ConfigInputException('Network ID cannot be blank.');
  }
  if (RegExp(r'[\x00-\x1f/\\]').hasMatch(candidate)) {
    throw const ConfigInputException(
      'Network ID cannot contain control characters or path separators.',
    );
  }
  if (current.containsKey(candidate)) {
    throw ConfigInputException('Network ID "$candidate" already exists.');
  }
  if (current.values.any((n) => n.networkName.trim() == candidate)) {
    throw ConfigInputException(
      'Network ID "$candidate" collides with an existing network name.',
    );
  }
  return candidate;
}

void _checkConcurrency(ResolvedNetwork resolved, DateTime? expected) {
  if (expected == null) return;
  final actual = resolved.network.updatedAt.toUtc();
  if (!actual.isAtSameMomentAs(expected.toUtc())) {
    throw NetworkConflictException(
      networkId: resolved.id,
      expectedUpdatedAt: expected,
      actualUpdatedAt: actual,
    );
  }
}

void _assertValid(
  Network network, {
  required String networkId,
  required Map<String, Network> otherNetworks,
}) {
  final validation = validateNetworkModel(
    network,
    networkId: networkId,
    otherNetworks: otherNetworks,
    checkUniqueName: true,
  );
  if (!validation.valid) {
    throw ConfigValidationFailureException(validation);
  }
}

String _parseListener(String raw) {
  _parseUri(raw, 'listener');
  return raw.trim();
}

Uri _parseUri(String raw, String kind) {
  final trimmed = raw.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    throw ConfigInputException('Invalid $kind URI: "$raw".');
  }
  return uri;
}

Node _parseNode(String raw) {
  final uri = _parseUri(raw, 'peer');
  return Node(name: uri.toString(), url: uri);
}
