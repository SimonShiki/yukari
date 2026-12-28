import 'dart:async';

import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:signals/signals.dart';

import '../models/models.dart' hide Peer;
import 'backend.dart';
import 'ipc/ipc_client.dart';
import 'ipc/ipc_endpoint.dart';
import 'service_backend_codecs.dart';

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
  final _changes = StreamController<void>.broadcast();
  Peer? _client;
  Future<Peer>? _connecting;
  bool _foreground = true;
  bool _allowDropReconnect = false;
  bool _disposed = false;

  @override
  BackendKind get kind => BackendKind.service;

  @override
  ReadonlySignal<BackendStatus> get status => _status;

  @override
  Stream<void> get instanceChanges => _changes.stream;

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
  void setAppForeground(bool foreground) {
    if (_disposed || _foreground == foreground) return;
    _foreground = foreground;
    if (foreground) _reconnectOnResume();
  }

  @override
  Future<Map<String, Map<String, Object?>>> collectInfos() async =>
      decodeCollectInfos(await _request('collect'));

  @override
  Future<Map<String, Object?>?> collectInstanceInfo(String id) async {
    try {
      final raw = await _request('collectInstanceInfo', {'id': id});
      return decodeOptionalJsonObject(raw, 'collectInstanceInfo');
    } on RpcException catch (error) {
      if (error.code == -32601) return (await collectInfos())[id];
      rethrow;
    }
  }

  @override
  Future<InstanceEventBatch?> drainInstanceEvents(
    String id, {
    int afterSeq = 0,
    int limit = 200,
  }) async {
    try {
      final raw = await _request('drainInstanceEvents', {
        'id': id,
        'afterSeq': afterSeq,
        'limit': limit,
      });
      return decodeEventBatch(raw);
    } on RpcException catch (error) {
      if (error.code == -32601) return null;
      rethrow;
    }
  }

  @override
  Future<void> start(String id, Network network) =>
      _request('start', {'id': id}, null, false);

  @override
  Future<void> patchConfig(String id, Network previous, Network next) =>
      _request('patch', {'id': id}, null, false);

  @override
  Future<void> stop(List<String> ids) => _request('stop', {'ids': ids});

  @override
  Future<AclStats?> getAclStats(String id) async {
    try {
      final map = decodeOptionalJsonObject(
        await _request('getAclStats', {'id': id}),
        'getAclStats',
      );
      return map == null ? null : AclStats.fromJson(map);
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

  @override
  Future<void> setLogLevel(RuntimeLogLevel level) async {
    try {
      await _request('setLogLevel', {'level': level.name});
    } on RpcException catch (error) {
      if (error.code != -32601) rethrow;
    }
  }

  @override
  Future<RuntimeLogBatch> drainRuntimeLogs({
    int afterSeq = 0,
    int limit = 200,
  }) async {
    try {
      final raw = await _request('drainRuntimeLogs', {
        'afterSeq': afterSeq,
        'limit': limit,
      });
      return decodeRuntimeLogBatch(raw);
    } on RpcException catch (error) {
      if (error.code == -32601) return RuntimeLogBatch.empty;
      rethrow;
    }
  }

  @override
  Future<NatProbe> probeNat({
    List<String> udpServers = const [],
    List<String> tcpServers = const [],
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final rpcTimeout = timeout + const Duration(seconds: 2);
    try {
      final raw = await _request('probeNat', {
        if (udpServers.isNotEmpty) 'udpServers': udpServers,
        if (tcpServers.isNotEmpty) 'tcpServers': tcpServers,
        'timeoutMs': timeout.inMilliseconds,
      }, rpcTimeout > requestTimeout ? rpcTimeout : requestTimeout);
      return decodeNatProbe(raw);
    } on RpcException catch (error) {
      if (error.code == -32601) return const NatProbe();
      rethrow;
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
    await _changes.close();
    await _client?.close();
  }

  void _emitChange() {
    if (!_disposed && !_changes.isClosed && _changes.hasListener) {
      _changes.add(null);
    }
  }

  Future<Object?> _request(
    String method, [
    Object? params,
    Duration? timeout,
    bool retryOnDisconnect = true,
  ]) async {
    final reused = _client != null && !_client!.isClosed;
    final client = await _connect();
    try {
      return await _send(client, method, params, timeout);
    } on RpcException {
      _allowDropReconnect = true;
      rethrow;
    } catch (error) {
      if (!reused ||
          !retryOnDisconnect ||
          _disposed ||
          error is TimeoutException) {
        rethrow;
      }
      _dropClient(client);
      return _send(await _connect(), method, params, timeout);
    }
  }

  Future<Object?> _send(
    Peer client,
    String method,
    Object? params,
    Duration? timeout,
  ) async {
    final result = await client
        .sendRequest(method, params)
        .timeout(timeout ?? requestTimeout);
    _allowDropReconnect = true;
    return result;
  }

  void _dropClient(Peer? client) {
    if (client == null) return;
    if (identical(_client, client)) _client = null;
    if (!client.isClosed) unawaited(client.close());
  }

  void _reconnectOnResume() {
    _dropClient(_client);
    _connect().ignore();
  }

  Future<Peer> _connect() {
    if (_disposed) return Future.error(StateError('Backend disposed'));
    if (_client case final client? when !client.isClosed) {
      return Future.value(client);
    }
    return _connecting ??= _open().whenComplete(() => _connecting = null);
  }

  Future<Peer> _open({bool fromDropReconnect = false}) async {
    final Peer client;
    try {
      final endpoint = await _locate();
      if (_disposed) throw StateError('Backend disposed');
      client = await connectIpc(
        endpoint,
        notifications: {'instanceChanges': (_) => _emitChange()},
      );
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
    _allowDropReconnect = !fromDropReconnect;
    client.done.whenComplete(() {
      if (_disposed || !identical(_client, client)) return;
      _client = null;
      if (!_foreground) {
        // Aggressive background policies (e.g. ColorOS) may close idle
        // sockets while frozen/backgrounded; reconnect on foreground instead
        // of falsely reporting the service unavailable.
        return;
      }
      if (_allowDropReconnect) {
        _allowDropReconnect = false;
        _connecting ??= _open(
          fromDropReconnect: true,
        ).whenComplete(() => _connecting = null);
        _connecting!.ignore();
        return;
      }
      _status.value = BackendStatus.unavailable;
    }).ignore();
    _status.value = BackendStatus.ready;
    return _client = client;
  }
}
