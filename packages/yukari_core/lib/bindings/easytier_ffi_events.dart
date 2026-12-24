part of 'easytier_ffi_native.dart';

/// Raw EasyTier information for one running instance named [name], or null
/// when no matching instance exists.
Map<String, Object?>? collectInstanceInfo(String name) => using((arena) {
  final result = native.yukari_collect_instance_info(_utf8Slice(arena, name));
  try {
    return consumeNativeResult<Map<String, Object?>?>(
      result,
      'yukari_collect_instance_info',
      (bytes) {
        if (bytes.isEmpty) return null;
        final decoded = _utf8JsonDecoder.convert(bytes);
        if (decoded is! Map<String, Object?>) {
          throw const FormatException(
            'yukari_collect_instance_info did not return a JSON object',
          );
        }
        return decoded;
      },
    );
  } on EasyTierFfiException catch (error) {
    if (error.code == native.YUKARI_ERR_NOT_FOUND) return null;
    rethrow;
  }
});

/// Lightweight lifecycle summaries for all instances without peer/route
/// aggregation.
List<InstanceSummary> listInstances() {
  final result = native.yukari_list_instances();
  return consumeNativeResult(result, 'yukari_list_instances', (bytes) {
    if (bytes.isEmpty) return const <InstanceSummary>[];
    final decoded = _utf8JsonDecoder.convert(bytes);
    if (decoded is! List<Object?>) {
      throw const FormatException(
        'yukari_list_instances did not return a JSON array',
      );
    }
    return [
      for (final item in decoded)
        switch (item) {
          final Map<String, Object?> map => InstanceSummary.fromJson(map),
          _ => throw const FormatException(
            'yukari_list_instances entry is not a JSON object',
          ),
        },
    ];
  });
}

/// Drains buffered native events newer than [afterSeq] for instance [name],
/// returning null when the instance does not exist.
InstanceEventBatch? drainInstanceEvents(
  String name, {
  int afterSeq = 0,
  int limit = 200,
}) => using((arena) {
  final result = native.yukari_drain_instance_events(
    _utf8Slice(arena, name),
    afterSeq,
    limit,
  );
  try {
    return consumeNativeResult<InstanceEventBatch?>(
      result,
      'yukari_drain_instance_events',
      (bytes) {
        if (bytes.isEmpty) return InstanceEventBatch.empty;
        final decoded = _utf8JsonDecoder.convert(bytes);
        if (decoded is! Map<String, Object?>) {
          throw const FormatException(
            'yukari_drain_instance_events did not return a JSON object',
          );
        }
        return InstanceEventBatch.fromJson(decoded);
      },
    );
  } on EasyTierFfiException catch (error) {
    if (error.code == native.YUKARI_ERR_NOT_FOUND) return null;
    rethrow;
  }
});

/// Installs or clears (when [callback] is null pointer) the global native
/// event notification callback.
void setEventCallback(native.YukariEventNotifyCb callback) {
  native.yukari_set_event_callback(callback);
}
