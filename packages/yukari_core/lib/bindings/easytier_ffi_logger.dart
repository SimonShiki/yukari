part of 'easytier_ffi_native.dart';

/// Initializes the process-wide EasyTier runtime logger at [level].
///
/// Idempotent: if already initialized, updates the active level and
/// [emitPlatformSink] flag instead of failing.
void initLogger({
  RuntimeLogLevel level = RuntimeLogLevel.off,
  bool emitPlatformSink = true,
}) {
  using((arena) {
    final result = native.yukari_init_logger(
      _utf8Slice(arena, level.name),
      emitPlatformSink,
    );
    _consumeEmpty(result, 'yukari_init_logger');
  });
}

/// Updates the process-wide EasyTier runtime log level.
void setLogLevel(RuntimeLogLevel level) {
  using((arena) {
    final result = native.yukari_set_log_level(_utf8Slice(arena, level.name));
    _consumeEmpty(result, 'yukari_set_log_level');
  });
}

/// Drains buffered process-wide EasyTier runtime log records newer than
/// [afterSeq], returning at most [limit] entries ordered oldest-first.
RuntimeLogBatch drainRuntimeLogs({int afterSeq = 0, int limit = 200}) {
  if (afterSeq < 0) {
    throw ArgumentError.value(afterSeq, 'afterSeq', 'must be non-negative');
  }
  if (limit < 0) {
    throw ArgumentError.value(limit, 'limit', 'must be non-negative');
  }
  final result = native.yukari_drain_runtime_logs(afterSeq, limit);
  return consumeNativeResult<RuntimeLogBatch>(
    result,
    'yukari_drain_runtime_logs',
    (bytes) {
      if (bytes.isEmpty) return RuntimeLogBatch.empty;
      final decoded = _utf8JsonDecoder.convert(bytes);
      if (decoded is! Map<String, Object?>) {
        throw const FormatException(
          'yukari_drain_runtime_logs did not return a JSON object',
        );
      }
      return RuntimeLogBatch.fromJson(decoded);
    },
  );
}
