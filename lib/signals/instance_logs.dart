import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:signals/signals.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/instance_event.dart';
import 'package:yukari_core/models/log_entry.dart';

/// Upper bound of entries kept per network, newest first.
const maxLogEntries = 2000;

/// Default page size when draining buffered native events.
const defaultLogDrainLimit = 200;

final Map<String, Signal<List<LogEntry>>> _logs = {};
final Map<String, int> _cursors = {};
final Map<String, int> _generations = {};
final Map<String, Future<void>> _draining = {};

/// Log history of the network stored under [id], newest first.
///
/// Populated incrementally by [drainInstanceLogs] using monotonic sequence
/// cursors from the backend's event ring buffer.
ReadonlySignal<List<LogEntry>> instanceLogs(String id) =>
    _logs.putIfAbsent(id, () => signal(const []));

/// Drains all buffered events newer than the last recorded cursor for [id].
///
/// Concurrent calls for the same [id] coalesce into a single drain pass.
/// Returns without clearing visible logs if the instance is not running or the
/// backend does not support event draining.
Future<void> drainInstanceLogs(
  String id,
  NetworkBackend backend, {
  int limit = defaultLogDrainLimit,
}) {
  final existing = _draining[id];
  if (existing != null) return existing;
  final generation = _generations[id] ?? 0;
  final started = _drainLoop(id, backend, generation, limit);
  _draining[id] = started;
  return started.whenComplete(() {
    if (identical(_draining[id], started)) _draining.remove(id);
  });
}

Future<void> _drainLoop(
  String id,
  NetworkBackend backend,
  int generation,
  int limit,
) async {
  final pageSize = math.max(limit, 1);
  final maxPages = (maxLogEntries / pageSize).ceil() + 2;
  for (var page = 0; page < maxPages; page++) {
    final afterSeq = _cursors[id] ?? 0;
    final batch = await backend.drainInstanceEvents(
      id,
      afterSeq: afterSeq,
      limit: pageSize,
    );
    if ((_generations[id] ?? 0) != generation || batch == null) return;
    if (afterSeq > 0 && batch.latestSeq < afterSeq) {
      // Sequence moved backward: the instance restarted and reset its buffer.
      _cursors.remove(id);
      _logs[id]?.value = const [];
      if (batch.latestSeq == 0) return;
      continue;
    }
    final cursor = _applyInstanceEventBatch(id, batch);
    if (cursor >= batch.latestSeq || batch.events.length < pageSize) return;
  }
}

/// Applies one ordered [batch] (oldest-first) into [id]'s log history and
/// returns the updated monotonic sequence cursor.
int _applyInstanceEventBatch(String id, InstanceEventBatch batch) {
  final afterSeq = _cursors[id] ?? 0;
  final fresh = [
    for (final event in batch.events)
      if (event.seq > afterSeq) event,
  ];
  if (fresh.isEmpty) {
    final nextCursor = math.max(afterSeq, batch.latestSeq);
    _cursors[id] = nextCursor;
    return nextCursor;
  }
  final nextCursor = fresh.last.seq;
  _cursors[id] = nextCursor;
  final log = _logs.putIfAbsent(id, () => signal(const []));
  final current = log.peek();
  final added = fresh.reversed.map((event) => event.toLogEntry()).toList();
  final kept = math.max(0, maxLogEntries - added.length);
  log.value = List.unmodifiable([
    ...added.take(maxLogEntries),
    ...current.take(kept),
  ]);
  return nextCursor;
}

/// Forgets the history and cursor, such as when the network restarts or is
/// deleted, invalidating any in-flight drain.
void clearInstanceLogs(String id) {
  _generations[id] = (_generations[id] ?? 0) + 1;
  _cursors.remove(id);
  _logs[id]?.value = const [];
}

/// Replaces [id]'s log entries directly for widget and controller tests.
@visibleForTesting
void seedInstanceLogs(String id, List<LogEntry> entries) {
  _logs.putIfAbsent(id, () => signal(const [])).value = List.unmodifiable(
    entries,
  );
}
