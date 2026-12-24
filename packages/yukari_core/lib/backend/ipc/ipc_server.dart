import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:json_rpc_2/json_rpc_2.dart';

import 'ipc_channel.dart';

/// A JSON-RPC method of the service.
typedef IpcMethod = FutureOr<Object?> Function(Parameters params);

/// The service's side of the IPC: serves [methods] over JSON-RPC 2.0 to
/// peers that [admits] lets in and that first call `hello` with [token].
///
/// Until then every call fails with [accessDenied], frames are limited to
/// [helloFrameLength], and peers that take longer than [helloTimeout] are
/// dropped.
final class IpcServer {
  IpcServer(
    this._server, {
    required this.methods,
    this.token,
    this.admits,
    this.helloTimeout = const Duration(seconds: 5),
  }) {
    _server.listen(_serve);
  }

  final ServerSocket _server;
  final Map<String, IpcMethod> methods;

  /// The secret peers must present, or null when the transport itself
  /// restricts access.
  final String? token;

  /// Decides from the connection alone whether a peer may talk at all, such
  /// as by the user the kernel says it runs as; peers it turns away are
  /// dropped unheard.
  final bool Function(Socket peer)? admits;
  final Duration helloTimeout;
  final _peers = <Socket>{};
  final _authenticatedPeers = <Peer>{};

  /// Sends a JSON-RPC notification to every authenticated client.
  void broadcastNotification(String method, [Object? params]) {
    for (final peer in _authenticatedPeers.toList(growable: false)) {
      if (peer.isClosed) continue;
      try {
        peer.sendNotification(method, params);
      } catch (_) {
        // Ignore disconnecting peers; their listen future cleans them up.
      }
    }
  }

  Future<void> close() async {
    await _server.close();
    for (final peer in _peers.toList()) {
      peer.destroy();
    }
  }

  void _serve(Socket socket) {
    if (admits case final admits? when !admits(socket)) {
      socket.destroy();
      return;
    }
    final reader = FrameReader(maxLength: helloFrameLength);
    final peer = Peer.withoutJson(frameChannel(socket, reader));
    final hello = Timer(helloTimeout, socket.destroy);
    var authenticated = false;

    peer.registerMethod('hello', (Parameters params) {
      if (!_accepts(params['token'].valueOr(null))) {
        throw RpcException(accessDenied, 'Access denied');
      }
      hello.cancel();
      authenticated = true;
      _authenticatedPeers.add(peer);
      reader.maxLength = maxFrameLength;
    });
    for (final MapEntry(key: name, value: method) in methods.entries) {
      peer.registerMethod(name, (Parameters params) {
        if (!authenticated) throw RpcException(accessDenied, 'Access denied');
        return method(params);
      });
    }

    _peers.add(socket);
    peer.listen().whenComplete(() {
      hello.cancel();
      _authenticatedPeers.remove(peer);
      _peers.remove(socket);
      socket.destroy();
    }).ignore();
  }

  bool _accepts(Object? presented) {
    final expected = token;
    if (expected == null) return true;
    if (presented is! String) return false;
    // Compare in constant time so the token cannot be guessed bytewise.
    final a = utf8.encode(expected), b = utf8.encode(presented);
    var difference = a.length ^ b.length;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ (i < b.length ? b[i] : 0);
    }
    return difference == 0;
  }
}
