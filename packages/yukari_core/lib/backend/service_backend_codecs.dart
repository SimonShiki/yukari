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
        _ => throw FormatException(
          'collect entry "$key" is not a JSON object',
        ),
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

List<InstanceSummary> decodeInstanceSummaries(Object? raw) {
  if (raw is! List<Object?>) {
    throw const FormatException('listInstances did not return a JSON array');
  }
  return [
    for (final item in raw)
      switch (item) {
        final Map<String, Object?> map => InstanceSummary.fromJson(map),
        _ => throw const FormatException(
          'listInstances entry is not a JSON object',
        ),
      },
  ];
}

InstanceEventBatch? decodeEventBatch(Object? raw) {
  final map = decodeOptionalJsonObject(raw, 'drainInstanceEvents');
  return map == null ? null : InstanceEventBatch.fromJson(map);
}
