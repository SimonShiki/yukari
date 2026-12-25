import 'dart:convert';

import '../models/models.dart';

Map<String, Map<String, Object?>> decodeCollectInfos(Object? raw) {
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
        _ => throw FormatException('collect entry "$key" is not a JSON object'),
      },
  };
}

Map<String, Object?>? decodeOptionalJsonObject(Object? raw, String operation) {
  if (raw == null) return null;
  if (raw is! Map<String, Object?>) {
    throw FormatException('$operation did not return a JSON object');
  }
  return raw;
}

InstanceEventBatch? decodeEventBatch(Object? raw) {
  final map = decodeOptionalJsonObject(raw, 'drainInstanceEvents');
  return map == null ? null : InstanceEventBatch.fromJson(map);
}

NatProbe decodeNatProbe(Object? raw) {
  final map = decodeOptionalJsonObject(raw, 'probeNat');
  if (map == null) {
    throw const FormatException('probeNat did not return a JSON object');
  }
  return NatProbe.fromJson(map);
}

RuntimeLogBatch decodeRuntimeLogBatch(Object? raw) {
  final map = decodeOptionalJsonObject(raw, 'drainRuntimeLogs');
  if (map == null) {
    throw const FormatException(
      'drainRuntimeLogs did not return a JSON object',
    );
  }
  return RuntimeLogBatch.fromJson(map);
}
