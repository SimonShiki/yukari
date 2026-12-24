import 'dart:convert';

import 'log_entry.dart';

/// One event captured from EasyTier's native instance event bus, keyed by a
/// monotonically increasing [seq] per instance lifecycle.
final class InstanceEvent {
  const InstanceEvent({
    required this.seq,
    required this.timestampMs,
    required this.event,
  });

  factory InstanceEvent.fromJson(Map<String, Object?> json) {
    final seq = json['seq'];
    if (seq is! int) {
      throw const FormatException('InstanceEvent "seq" must be an int');
    }
    final timestampMs = json['timestamp_ms'];
    if (timestampMs is! int) {
      throw const FormatException(
        'InstanceEvent "timestamp_ms" must be an int',
      );
    }
    return InstanceEvent(
      seq: seq,
      timestampMs: timestampMs,
      event: json['event'],
    );
  }

  /// Monotonic 1-based sequence number assigned by the native ring buffer.
  final int seq;

  /// Wall-clock timestamp in milliseconds since the Unix epoch.
  final int timestampMs;

  /// Serde externally-tagged `GlobalCtxEvent` payload.
  final Object? event;

  /// UTC timestamp derived from [timestampMs].
  DateTime get time =>
      DateTime.fromMillisecondsSinceEpoch(timestampMs, isUtc: true);

  Map<String, Object?> toJson() => {
    'seq': seq,
    'timestamp_ms': timestampMs,
    'event': event,
  };

  /// Converts this event into a UI [LogEntry] preserving its [seq].
  LogEntry toLogEntry() {
    final timestamp = time;
    final raw = jsonEncode({
      'seq': seq,
      'time': timestamp.toIso8601String(),
      'event': event,
    });
    return LogEntry.fromEvent(
      seq: seq,
      time: timestamp,
      event: event,
      raw: raw,
    );
  }
}

/// Paginated response returned by `drainInstanceEvents`.
final class InstanceEventBatch {
  const InstanceEventBatch({
    required this.latestSeq,
    required this.dropped,
    required this.events,
  });

  /// Empty batch for idle or uninitialized buffers.
  static const empty = InstanceEventBatch(
    latestSeq: 0,
    dropped: false,
    events: [],
  );

  factory InstanceEventBatch.fromJson(Map<String, Object?> json) {
    final latestSeq = json['latest_seq'];
    if (latestSeq is! int) {
      throw const FormatException(
        'InstanceEventBatch "latest_seq" must be an int',
      );
    }
    final dropped = json['dropped'];
    if (dropped is! bool) {
      throw const FormatException(
        'InstanceEventBatch "dropped" must be a bool',
      );
    }
    final rawEvents = json['events'];
    if (rawEvents is! List<Object?>) {
      throw const FormatException(
        'InstanceEventBatch "events" must be a list',
      );
    }
    final events = <InstanceEvent>[
      for (final item in rawEvents)
        switch (item) {
          final Map<String, Object?> map => InstanceEvent.fromJson(map),
          _ => throw const FormatException(
            'InstanceEventBatch event entry must be a JSON object',
          ),
        },
    ];
    return InstanceEventBatch(
      latestSeq: latestSeq,
      dropped: dropped,
      events: events,
    );
  }

  /// Latest sequence number observed by the native ring buffer.
  final int latestSeq;

  /// Whether events after the requested cursor were evicted or lagged.
  final bool dropped;

  /// Events with `seq > afterSeq`, ordered oldest-first.
  final List<InstanceEvent> events;

  Map<String, Object?> toJson() => {
    'latest_seq': latestSeq,
    'dropped': dropped,
    'events': [for (final event in events) event.toJson()],
  };
}
