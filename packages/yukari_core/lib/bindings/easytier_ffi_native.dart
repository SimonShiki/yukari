import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:meta/meta.dart' show visibleForTesting;

import '../models/instance_event.dart';
import '../models/nat_probe.dart';
import '../models/runtime_log.dart';
import 'easytier_ffi_exception.dart';
import 'generated/easytier.g.dart' as native;
import 'mobile_tun_config.dart';

export 'mobile_tun_config.dart';

part 'easytier_ffi_events.dart';
part 'easytier_ffi_logger.dart';

final _utf8JsonDecoder = utf8.decoder.fuse(json.decoder);
final _jsonUtf8Encoder = JsonUtf8Encoder();
final _emptyBytes = Uint8List(0).asUnmodifiableView();

native.YukariStr _bytesSlice(
  Arena arena,
  List<int> bytes, {
  bool nonNullWhenEmpty = false,
}) {
  final str = arena<native.YukariStr>();
  if (bytes.isEmpty) {
    str.ref
      ..ptr = nonNullWhenEmpty ? arena<Uint8>(1) : nullptr
      ..len = 0;
    return str.ref;
  }
  final nativeBytes = arena<Uint8>(bytes.length);
  nativeBytes.asTypedList(bytes.length).setAll(0, bytes);
  str.ref
    ..ptr = nativeBytes
    ..len = bytes.length;
  return str.ref;
}

native.YukariStr _utf8Slice(Arena arena, String value) =>
    _bytesSlice(arena, utf8.encode(value));

native.YukariStr _optionalUtf8Slice(Arena arena, String? value) {
  if (value == null) {
    final str = arena<native.YukariStr>();
    str.ref
      ..ptr = nullptr
      ..len = 0;
    return str.ref;
  }
  return _bytesSlice(arena, utf8.encode(value), nonNullWhenEmpty: true);
}

/// Consumes a [native.YukariResult], decoding its immutable payload view or
/// throwing [EasyTierFfiException] on failure, and always releasing [result.data].
///
/// Exported for tests.
@visibleForTesting
T consumeNativeResult<T>(
  native.YukariResult result,
  String operation,
  T Function(Uint8List bytes) decode, {
  void Function(native.YukariBuf) release = native.yukari_buf_free,
}) {
  final buf = result.data;
  try {
    if (buf.len > 0 && buf.ptr == nullptr) {
      throw StateError(
        '$operation returned a null buffer with length ${buf.len}',
      );
    }
    final bytes = buf.len == 0
        ? _emptyBytes
        : buf.ptr.asTypedList(buf.len).asUnmodifiableView();
    if (result.status != native.YUKARI_OK) {
      final message = bytes.isEmpty
          ? 'EasyTier did not return an error message'
          : utf8.decode(bytes, allowMalformed: true);
      throw EasyTierFfiException(operation, message, result.status);
    }
    return decode(bytes);
  } finally {
    release(buf);
  }
}

void _consumeEmpty(native.YukariResult result, String operation) =>
    consumeNativeResult<void>(result, operation, (_) {});

/// Validates an EasyTier TOML [config] without starting an instance.
void parseConfig(String config) {
  using((arena) {
    final result = native.yukari_parse_config(_utf8Slice(arena, config));
    _consumeEmpty(result, 'yukari_parse_config');
  });
}

/// Recovers any leftover EasyTier `/etc/resolv.conf` changes after an unclean shutdown.
void recoverSystemDns() {
  final result = native.yukari_recover_system_dns();
  _consumeEmpty(result, 'yukari_recover_system_dns');
}

/// Starts an instance from the TOML [config] in the background.
void runNetworkInstance(String config) {
  using((arena) {
    final result = native.yukari_start_instance(_utf8Slice(arena, config));
    _consumeEmpty(result, 'yukari_start_instance');
  });
}

T _withStringSlices<T>(
  List<String> values,
  T Function(Pointer<native.YukariStr> slices, int len) action,
) {
  if (values.isEmpty) return action(nullptr, 0);
  return using((arena) {
    final encoded = <Uint8List>[for (final value in values) utf8.encode(value)];
    var totalLength = 0;
    for (final bytes in encoded) {
      totalLength += bytes.length;
    }

    final buffer = totalLength == 0 ? nullptr : arena<Uint8>(totalLength);
    final bufferView = totalLength == 0
        ? null
        : buffer.asTypedList(totalLength);
    final slices = arena<native.YukariStr>(values.length);

    var offset = 0;
    for (var i = 0; i < encoded.length; i++) {
      final bytes = encoded[i];
      if (bytes.isEmpty) {
        slices[i]
          ..ptr = nullptr
          ..len = 0;
      } else {
        bufferView!.setAll(offset, bytes);
        slices[i]
          ..ptr = buffer + offset
          ..len = bytes.length;
        offset += bytes.length;
      }
    }

    return action(slices, values.length);
  });
}

/// Stops the instances named [names].
void deleteNetworkInstances(List<String> names) {
  if (names.isEmpty) return;
  _withStringSlices(names, (slices, len) {
    final result = native.yukari_stop_instances(slices, len);
    _consumeEmpty(result, 'yukari_stop_instances');
  });
}

/// Stops all owned running instances.
void stopAllNetworkInstances() {
  final result = native.yukari_stop_all_instances();
  _consumeEmpty(result, 'yukari_stop_all_instances');
}

/// Running instances' information as decoded JSON objects, keyed by instance name.
Map<String, Map<String, Object?>> collectNetworkInfos() {
  final result = native.yukari_collect_infos();
  return consumeNativeResult(result, 'yukari_collect_infos', (bytes) {
    if (bytes.isEmpty) return const <String, Map<String, Object?>>{};
    final decoded = _utf8JsonDecoder.convert(bytes);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException(
        'yukari_collect_infos did not return a JSON object',
      );
    }
    return <String, Map<String, Object?>>{
      for (final MapEntry(:key, :value) in decoded.entries)
        key: switch (value) {
          final Map<String, Object?> info => info,
          _ => throw FormatException(
            'yukari_collect_infos entry "$key" is not a JSON object',
          ),
        },
    };
  });
}

/// Computes the aggregated mobile TUN configuration for [instanceNames].
MobileTunConfig getMobileTunConfig(List<String> instanceNames) =>
    _withStringSlices(instanceNames, (slices, len) {
      final result = native.yukari_get_mobile_tun_config(slices, len);
      return consumeNativeResult(result, 'yukari_get_mobile_tun_config', (
        bytes,
      ) {
        return MobileTunConfig.fromJson(_utf8JsonDecoder.convert(bytes));
      });
    });

/// Attaches [fd] to the mobile shared virtual NIC for [instanceNames]
/// (or detaches all running TUN instances when [fd] <= 0).
MobileTunConfig attachMobileTunFd(
  int fd, [
  List<String> instanceNames = const [],
]) => _withStringSlices(instanceNames, (slices, len) {
  final result = native.yukari_attach_mobile_tun_fd(fd, slices, len);
  return consumeNativeResult(result, 'yukari_attach_mobile_tun_fd', (bytes) {
    return MobileTunConfig.fromJson(_utf8JsonDecoder.convert(bytes));
  });
});

/// Calls an EasyTier management JSON-RPC method and returns the decoded response.
Object? callJsonRpc({
  required String serviceName,
  required String methodName,
  String? domainName,
  Object? payload = const <String, Object?>{},
}) {
  return using((arena) {
    final result = native.yukari_call_json_rpc(
      _utf8Slice(arena, serviceName),
      _utf8Slice(arena, methodName),
      _optionalUtf8Slice(arena, domainName),
      _bytesSlice(arena, _jsonUtf8Encoder.convert(payload)),
    );
    return consumeNativeResult(result, 'yukari_call_json_rpc', (bytes) {
      if (bytes.isEmpty) return null;
      return _utf8JsonDecoder.convert(bytes);
    });
  });
}

/// Applies a runtime configuration [patch] to the running instance named
/// [instanceName] via `api.config.ConfigRpcService/PatchConfig`.
void patchNetworkConfig(String instanceName, Map<String, Object?> patch) {
  callJsonRpc(
    serviceName: 'api.config.ConfigRpcService',
    methodName: 'PatchConfig',
    payload: {
      'instance': {
        'instance_selector': {'name': instanceName},
      },
      'patch': patch,
    },
  );
}

/// Fetches runtime ACL statistics for the running instance named
/// [instanceName] via `api.instance.AclManageRpcService/GetAclStats`.
///
/// Uses `instance_selector.name` in the request payload rather than
/// `domainName` because EasyTier rejects ambiguous domain selectors when
/// multiple instances run simultaneously.
Map<String, Object?>? getAclStats(String instanceName) {
  final response = callJsonRpc(
    serviceName: 'api.instance.AclManageRpcService',
    methodName: 'GetAclStats',
    payload: {
      'instance': {
        'instance_selector': {'name': instanceName},
      },
    },
  );
  if (response == null) return null;
  if (response is! Map<String, Object?>) {
    throw const FormatException('GetAclStats did not return a JSON object');
  }
  return response;
}

/// Probes NAT type and public addresses using EasyTier's standalone STUN detector.
NatProbe probeNat({
  List<String> udpServers = const [],
  List<String> tcpServers = const [],
  Duration timeout = const Duration(seconds: 10),
}) {
  final timeoutMs = timeout.inMilliseconds;
  if (timeoutMs <= 0) {
    throw ArgumentError.value(timeout, 'timeout', 'must be positive');
  }
  return _withStringSlices(udpServers, (udpSlices, udpLen) {
    return _withStringSlices(tcpServers, (tcpSlices, tcpLen) {
      final result = native.yukari_probe_nat(
        udpSlices,
        udpLen,
        tcpSlices,
        tcpLen,
        timeoutMs,
      );
      return consumeNativeResult(result, 'yukari_probe_nat', (bytes) {
        final decoded = _utf8JsonDecoder.convert(bytes);
        if (decoded is! Map<String, Object?>) {
          throw const FormatException(
            'yukari_probe_nat did not return a JSON object',
          );
        }
        return NatProbe.fromJson(decoded);
      });
    });
  });
}
