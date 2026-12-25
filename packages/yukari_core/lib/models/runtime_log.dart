/// Runtime log severity levels shared across `yukari_ffi`, `yukari_core`,
/// `yukari_service`, and the Flutter UI.
enum RuntimeLogLevel {
  off,
  error,
  warn,
  info,
  debug,
  trace;

  /// Parses [value] case-insensitively, accepting EasyTier aliases (`disabled`
  /// and `warning`), or returns null when unrecognized.
  static RuntimeLogLevel? tryParse(String value) =>
      switch (value.trim().toLowerCase()) {
        'off' || 'disabled' => RuntimeLogLevel.off,
        'error' => RuntimeLogLevel.error,
        'warn' || 'warning' => RuntimeLogLevel.warn,
        'info' => RuntimeLogLevel.info,
        'debug' => RuntimeLogLevel.debug,
        'trace' => RuntimeLogLevel.trace,
        _ => null,
      };

  /// Parses [value] case-insensitively, throwing [FormatException] when
  /// unrecognized.
  static RuntimeLogLevel parse(String value) =>
      tryParse(value) ??
      (throw FormatException('Invalid RuntimeLogLevel: "$value"'));
}

/// One process-wide EasyTier runtime log record captured by `yukari_ffi`.
final class RuntimeLogEntry {
  const RuntimeLogEntry({
    required this.seq,
    required this.timestampMs,
    required this.level,
    required this.target,
    required this.message,
  });

  factory RuntimeLogEntry.fromJson(Map<String, Object?> json) {
    final seq = json['seq'];
    if (seq is! int) {
      throw const FormatException('RuntimeLogEntry "seq" must be an int');
    }
    final timestampMs = json['timestamp_ms'];
    if (timestampMs is! int) {
      throw const FormatException(
        'RuntimeLogEntry "timestamp_ms" must be an int',
      );
    }
    final rawLevel = json['level'];
    if (rawLevel is! String) {
      throw const FormatException('RuntimeLogEntry "level" must be a String');
    }
    final level = RuntimeLogLevel.parse(rawLevel);
    final target = json['target'];
    if (target is! String) {
      throw const FormatException('RuntimeLogEntry "target" must be a String');
    }
    final message = json['message'];
    if (message is! String) {
      throw const FormatException('RuntimeLogEntry "message" must be a String');
    }
    return RuntimeLogEntry(
      seq: seq,
      timestampMs: timestampMs,
      level: level,
      target: target,
      message: message,
    );
  }

  /// Monotonic 1-based sequence number assigned by the native ring buffer.
  final int seq;

  /// Wall-clock timestamp in milliseconds since the Unix epoch.
  final int timestampMs;

  /// Log severity level.
  final RuntimeLogLevel level;

  /// Logger target (module or category).
  final String target;

  /// Formatted log message.
  final String message;

  /// UTC timestamp derived from [timestampMs].
  DateTime get time =>
      DateTime.fromMillisecondsSinceEpoch(timestampMs, isUtc: true);

  Map<String, Object?> toJson() => {
    'seq': seq,
    'timestamp_ms': timestampMs,
    'level': level.name,
    'target': target,
    'message': message,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RuntimeLogEntry &&
          other.seq == seq &&
          other.timestampMs == timestampMs &&
          other.level == level &&
          other.target == target &&
          other.message == message;

  @override
  int get hashCode => Object.hash(seq, timestampMs, level, target, message);

  @override
  String toString() =>
      'RuntimeLogEntry(seq: $seq, level: ${level.name}, target: $target, message: $message)';
}

/// Paginated response returned by `drainRuntimeLogs`.
final class RuntimeLogBatch {
  const RuntimeLogBatch({
    required this.latestSeq,
    required this.dropped,
    required this.entries,
  });

  /// Empty batch for idle, uninitialized, or legacy backends.
  static const empty = RuntimeLogBatch(
    latestSeq: 0,
    dropped: false,
    entries: [],
  );

  factory RuntimeLogBatch.fromJson(Map<String, Object?> json) {
    final latestSeq = json['latest_seq'];
    if (latestSeq is! int) {
      throw const FormatException(
        'RuntimeLogBatch "latest_seq" must be an int',
      );
    }
    final dropped = json['dropped'];
    if (dropped is! bool) {
      throw const FormatException('RuntimeLogBatch "dropped" must be a bool');
    }
    final rawEntries = json['entries'];
    if (rawEntries is! List<Object?>) {
      throw const FormatException('RuntimeLogBatch "entries" must be a list');
    }
    final entries = <RuntimeLogEntry>[
      for (final item in rawEntries)
        switch (item) {
          final Map<String, Object?> map => RuntimeLogEntry.fromJson(map),
          _ => throw const FormatException(
            'RuntimeLogBatch entry must be a JSON object',
          ),
        },
    ];
    return RuntimeLogBatch(
      latestSeq: latestSeq,
      dropped: dropped,
      entries: entries,
    );
  }

  /// Latest sequence number observed by the native ring buffer.
  final int latestSeq;

  /// Whether log records after the requested cursor were evicted.
  final bool dropped;

  /// Log records with `seq > afterSeq`, ordered oldest-first.
  final List<RuntimeLogEntry> entries;

  Map<String, Object?> toJson() => {
    'latest_seq': latestSeq,
    'dropped': dropped,
    'entries': [for (final entry in entries) entry.toJson()],
  };
}
