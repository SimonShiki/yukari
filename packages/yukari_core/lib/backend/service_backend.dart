import 'dart:convert';

import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:signals/signals.dart';

import '../models/models.dart';
import 'backend.dart';

import 'ipc/ipc_client.dart';

import 'ipc/ipc_endpoint.dart';

/// Thrown when the background service cannot be reached.
final class ServiceUnavailableException implements Exception {
  const ServiceUnavailableException(this.cause);

  final Object cause;

  @override
  String toString() => 'The Yukari service is unavailable: $cause';
}

/// Runs instances in the privileged background service, reached over IPC.
///
/// The service reads networks from the shared store itself, so starting one
/// sends only its id. The connection is opened once and kept: while it is there
/// every request reuses it, and nothing reaches out on its own.
///
/// A service that restarts publishes the port and token it listens on again, so
/// the connection the app holds is gone. The next request then opens a new one
/// from what the service published, and only [retry] asks for a check before
/// that. [status] reports the answer the last attempt gave rather than
/// announcing each attempt, so a service that is down does not make the pages
/// that show it flicker.
class ServiceBackend extends NetworkBackend {
  ServiceBackend(
    this._locate, {
    bool autoConnect = true,
    this.requestTimeout = const Duration(seconds: 10),
  }) {
    if (autoConnect) {
      _connect().ignore();
    }
  }

  /// Finds the running service; see [IpcEndpoint.locate].
  final Future<IpcEndpoint> Function() _locate;
  final Duration requestTimeout;

  final _status = signal(BackendStatus.connecting);
  Client? _client;
  Future<Client>? _connecting;
  bool _disposed = false;

  @override
  BackendKind get kind => BackendKind.service;

  @override
  ReadonlySignal<BackendStatus> get status => _status;

  @override
  Future<void> retry() async {
    if (_disposed) return;
    try {
      await _connect();
    } catch (_) {
      // The check reported its answer through [status].
    }
  }

  @override
  Future<Map<String, Map<String, Object?>>> collectInfos() async {
    final raw = await _request('collect');
    if (raw is! Map<String, Object?>) {
      throw const FormatException('collect did not return a JSON object');
    }
    return <String, Map<String, Object?>>{
      for (final MapEntry(:key, :value) in raw.entries)
        key: switch (value) {
          final Map<String, Object?> info => info,
          final String encoded => switch (jsonDecode(encoded)) {
            final Map<String, Object?> info => info,
            _ => throw FormatException(
              'collect entry "$key" did not decode to a JSON object',
            ),
          },
          _ => throw FormatException(
            'collect entry "$key" is not a JSON object',
          ),
        },
    };
  }

  @override
  Future<void> start(String id, Network network) =>
      _request('start', {'id': id});

  @override
  Future<void> patchConfig(String id, Network previous, Network next) =>
      _request('patch', {'id': id});

  @override
  Future<void> stop(List<String> ids) => _request('stop', {'ids': ids});

  @override
  Future<AclStats?> getAclStats(String id) async {
    try {
      final raw = await _request('getAclStats', {'id': id});
      if (raw == null) return null;
      if (raw is! Map<String, Object?>) {
        throw const FormatException('getAclStats did not return a JSON object');
      }
      return AclStats.fromJson(raw);
    } on RpcException catch (error) {
      if (error.code == -32601) return null;
      rethrow;
    }
  }

  @override
  Future<void> applyAppProxy(AppProxyConfig config) async {
    try {
      await _request('reloadAppProxy');
    } on ServiceUnavailableException {
      // The config is saved on disk and will be applied when the service starts.
    } on RpcException catch (error) {
      if (error.code != -32601) rethrow;
    }
  }

  /// The service runs privileged, so every network may create its TUN.
  @override
  Future<TunAccess> tunAccess(Network network) async => TunAccess.granted;

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _status.dispose();
    await _client?.close();
  }

  Future<Object?> _request(String method, [Object? params]) async =>
      (await _connect()).sendRequest(method, params).timeout(requestTimeout);

  Future<Client> _connect() {
    if (_disposed) return Future.error(StateError('Backend disposed'));
    if (_client case final client? when !client.isClosed) {
      return Future.value(client);
    }
    return _connecting ??= _open().whenComplete(() => _connecting = null);
  }

  Future<Client> _open() async {
    final Client client;
    try {
      final endpoint = await _locate();
      if (_disposed) throw StateError('Backend disposed');
      client = await connectIpc(endpoint);
    } catch (error) {
      // The backend may have been disposed while locating the service, and
      // its status signal was disposed with it.
      if (!_disposed) _status.value = BackendStatus.unavailable;
      throw ServiceUnavailableException(error);
    }
    if (_disposed) {
      await client.close();
      throw StateError('Backend disposed');
    }
    client.done.whenComplete(() {
      if (!_disposed && identical(_client, client)) {
        _status.value = BackendStatus.unavailable;
      }
    }).ignore();
    _status.value = BackendStatus.ready;
    return _client = client;
  }
}
