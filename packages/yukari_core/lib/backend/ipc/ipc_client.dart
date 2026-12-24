import 'dart:async';
import 'dart:io';

import 'package:json_rpc_2/error_code.dart' as error_code;
import 'package:json_rpc_2/json_rpc_2.dart';

import 'ipc_channel.dart';
import 'ipc_endpoint.dart';

/// Connects to the service at [endpoint] and says hello, which fails with
/// an [RpcException] when the service rejects the token.
Future<Peer> connectIpc(
  IpcEndpoint endpoint, {
  Duration timeout = const Duration(seconds: 3),
  Map<String, void Function(Parameters)>? notifications,
}) async {
  final socket = await Socket.connect(
    endpoint.address,
    endpoint.port,
    timeout: timeout,
  );
  final peer = Peer.withoutJson(
    frameChannel(socket, FrameReader(maxLength: maxFrameLength)),
  );
  if (notifications != null) {
    for (final MapEntry(:key, :value) in notifications.entries) {
      peer.registerMethod(key, value);
    }
  }
  unawaited(peer.listen());
  try {
    await peer
        .sendRequest('hello', {'token': endpoint.token})
        .timeout(timeout);
    return peer;
  } catch (_) {
    await peer.close();
    rethrow;
  }
}

/// The version the service at [endpoint] runs, or null when it cannot be
/// reached; see `serviceVersion`.
Future<int?> runningServiceVersion(
  IpcEndpoint endpoint, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final Client client;
  try {
    client = await connectIpc(endpoint, timeout: timeout);
  } catch (_) {
    return null;
  }
  try {
    return await client.sendRequest('version').timeout(timeout) as int;
  } on RpcException catch (error) {
    // Services from before versions existed lack the method.
    if (error.code == error_code.METHOD_NOT_FOUND) return 0;
    rethrow;
  } finally {
    await client.close();
  }
}
