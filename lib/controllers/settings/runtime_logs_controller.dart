import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart'
    show FlutterError, TextEditingController, WidgetsBinding;
import 'package:signals/signals.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/models.dart';

import '../../signals/backend.dart' as backend_signals;
import '../../signals/locale.dart';
import '../../signals/settings.dart';
import '../../utils/file_save.dart';
import '../signal_scope.dart';

const _drainLimit = 200;
const _maxDrainPages = 10;

/// Remembers the highest cleared sequence number per backend instance so
/// leaving and reopening the viewer does not replay cleared native logs.
final _clearedSeqByBackend = Expando<int>('runtimeLogsClearedSeq');

typedef SaveRuntimeLogFile = Future<bool> Function(
  String name,
  String content, {
  required String mimeType,
  String? dialogTitle,
});

typedef CopyRuntimeLogText = Future<void> Function(String text);

/// Signals and actions for observing, filtering, searching, copying,
/// exporting, and tuning process-wide EasyTier runtime logs.
class RuntimeLogsController with SignalScope {
  RuntimeLogsController({
    required this.showMessage,
    ReadonlySignal<NetworkBackend>? backend,
    ReadonlySignal<RuntimeLogLevel>? logLevel,
    ReadonlySignal<int>? maxEntries,
    ReadonlySignal<Duration>? pollInterval,
    SaveRuntimeLogFile? saveFile,
    CopyRuntimeLogText? copyText,
  }) : _backend = backend ?? backend_signals.backend,
       _logLevel = logLevel ?? settings.behavior.logLevel,
       _maxEntries = maxEntries ?? settings.behavior.maxRuntimeLogs,
       _pollInterval = pollInterval ?? settings.behavior.runtimeLogPollInterval,
       _saveFile = saveFile ?? saveTextFile,
       _copyText = copyText ?? _defaultCopy;

  static Future<void> _defaultCopy(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  final void Function(String message) showMessage;
  final ReadonlySignal<NetworkBackend> _backend;
  final ReadonlySignal<RuntimeLogLevel> _logLevel;
  final ReadonlySignal<int> _maxEntries;
  final ReadonlySignal<Duration> _pollInterval;
  final SaveRuntimeLogFile _saveFile;
  final CopyRuntimeLogText _copyText;

  final TextEditingController searchController = TextEditingController();

  late final Signal<List<RuntimeLogEntry>> entries = own(
    const <RuntimeLogEntry>[],
  );
  late final Signal<bool> dropped = own(false);
  late final Signal<bool> paused = own(false);
  late final Signal<bool> exporting = own(false);
  late final Signal<RuntimeLogLevel?> filterLevel = own(null);
  late final Signal<String> searchQuery = own('');

  ReadonlySignal<RuntimeLogLevel> get logLevel => _logLevel;
  ReadonlySignal<int> get maxEntries => _maxEntries;
  ReadonlySignal<Duration> get pollInterval => _pollInterval;

  late final Computed<bool> hasQuery = derive(
    () => searchQuery.value.isNotEmpty,
  );
  late final Computed<bool> hasEntries = derive(() => entries.value.isNotEmpty);
  late final Computed<bool> hasVisibleEntries = derive(
    () => visibleEntries.value.isNotEmpty,
  );

  /// Per-level counts computed in a single pass over [entries].
  late final Computed<Map<RuntimeLogLevel, int>> levelCounts = derive(() {
    final counts = <RuntimeLogLevel, int>{};
    for (final entry in entries.value) {
      counts[entry.level] = (counts[entry.level] ?? 0) + 1;
    }
    return counts;
  });

  final Map<RuntimeLogLevel?, Computed<int>> _chipCounts = {};
  final Map<RuntimeLogLevel?, Computed<bool>> _chipSelected = {};

  /// Per-chip count signal so batches only rebuild chips whose count changed.
  ReadonlySignal<int> chipCount(RuntimeLogLevel? level) =>
      _chipCounts.putIfAbsent(
        level,
        () => derive(
          () => level == null
              ? entries.value.length
              : (levelCounts.value[level] ?? 0),
        ),
      );

  /// Per-chip selection signal so switching filters only rebuilds two chips.
  ReadonlySignal<bool> chipSelected(RuntimeLogLevel? level) => _chipSelected
      .putIfAbsent(level, () => derive(() => filterLevel.value == level));

  /// Filtered entries ordered newest-first for the viewer list.
  late final Computed<List<RuntimeLogEntry>> visibleEntries = derive(() {
    final filter = filterLevel.value;
    final query = searchQuery.value.trim().toLowerCase();
    final list = entries.value;
    final out = <RuntimeLogEntry>[];
    for (var i = list.length - 1; i >= 0; i--) {
      final entry = list[i];
      if (filter != null && entry.level != filter) continue;
      if (query.isNotEmpty &&
          !entry.message.toLowerCase().contains(query) &&
          !entry.target.toLowerCase().contains(query)) {
        continue;
      }
      out.add(entry);
    }
    return out;
  });

  final Map<int, Signal<bool>> _expanded = {};
  NetworkBackend? _lastBackend;
  int _cursor = 0;
  int _clearEpoch = 0;
  Future<void>? _clearing;
  bool _draining = false;
  bool _started = false;
  bool _disposed = false;
  Timer? _timer;

  ReadonlySignal<bool> entryExpanded(int seq) =>
      _expanded.putIfAbsent(seq, () => signal(false));

  void toggleExpanded(int seq) {
    final expanded = _expanded.putIfAbsent(seq, () => signal(false));
    expanded.value = !expanded.value;
  }

  /// Begins polling the active backend and watching limit/interval/backend changes.
  void start() {
    if (_disposed || _started) return;
    _started = true;
    addCleanup(
      effect(() {
        final max = _maxEntries.value;
        final current = entries.peek();
        if (current.length > max) {
          _setEntries(current.sublist(current.length - max));
        }
      }),
    );
    addCleanup(
      effect(() {
        final interval = _pollInterval.value;
        _timer?.cancel();
        _timer = Timer.periodic(interval, (_) {
          if (!paused.peek()) unawaited(refresh());
        });
      }),
    );
    var firstBackendSync = true;
    addCleanup(
      effect(() {
        final activeBackend = _backend.value;
        final ready = activeBackend.status.value == BackendStatus.ready;
        final skip = firstBackendSync;
        firstBackendSync = false;
        if (!skip && ready && !paused.peek()) unawaited(refresh());
      }),
    );
    unawaited(refresh());
  }

  /// Drains all new log entries newer than the current cursor (bounded to
  /// [_maxDrainPages] batches so reopening the page catches up immediately).
  Future<void> refresh() async {
    if (_disposed || _draining) return;
    if (_clearing case final clearing?) await clearing;
    if (_disposed || _draining) return;
    final activeBackend = _backend.peek();
    if (!identical(activeBackend, _lastBackend)) {
      _lastBackend = activeBackend;
      _cursor = _clearedSeqByBackend[activeBackend] ?? 0;
      if (dropped.peek()) dropped.value = false;
      // Clear previous backend entries so seq values never collide on ValueKey.
      if (entries.peek().isNotEmpty) _setEntries(const []);
    }
    if (activeBackend.status.peek() != BackendStatus.ready) return;

    final epoch = _clearEpoch;
    _draining = true;
    try {
      final incoming = <RuntimeLogEntry>[];
      var sawDropped = false;
      var cursor = _cursor;

      for (var page = 0; page < _maxDrainPages; page++) {
        final batch = await activeBackend.drainRuntimeLogs(
          afterSeq: cursor,
          limit: _drainLimit,
        );
        if (_disposed ||
            epoch != _clearEpoch ||
            !identical(activeBackend, _lastBackend)) {
          return;
        }
        // Native buffer reset (e.g. background service restarted).
        if (batch.latestSeq < cursor) {
          cursor = 0;
          _clearedSeqByBackend[activeBackend] = 0;
          incoming.clear();
          sawDropped = false;
          if (dropped.peek()) dropped.value = false;
          if (entries.peek().isNotEmpty) _setEntries(const []);
          continue;
        }
        if (batch.dropped) sawDropped = true;
        if (batch.entries.isNotEmpty) {
          for (final entry in batch.entries) {
            if (entry.seq > cursor) {
              incoming.add(entry);
              cursor = entry.seq;
            }
          }
        }
        if (batch.latestSeq <= cursor || batch.entries.length < _drainLimit) {
          if (batch.latestSeq > cursor) cursor = batch.latestSeq;
          break;
        }
      }

      _cursor = cursor;
      if (sawDropped && !dropped.peek()) dropped.value = true;
      if (incoming.isEmpty) return;

      final max = _maxEntries.peek();
      final merged = [...entries.peek(), ...incoming];
      _setEntries(
        merged.length > max ? merged.sublist(merged.length - max) : merged,
      );
    } catch (_) {
      // Ignore transient disconnect/disposal errors during background polling.
    } finally {
      _draining = false;
    }
  }

  void _setEntries(List<RuntimeLogEntry> next) {
    final kept = {for (final entry in next) entry.seq};
    final removed = <Signal<bool>>[];
    _expanded.removeWhere((seq, s) {
      if (kept.contains(seq)) return false;
      removed.add(s);
      return true;
    });
    entries.value = next;
    _disposeDeferred(removed);
  }

  static void _disposeDeferred(List<Signal<bool>> removed) {
    if (removed.isEmpty) return;
    void disposeAll() {
      for (final s in removed) {
        if (!s.disposed) s.dispose();
      }
    }

    try {
      // Defer disposal until after the frame unmounts removed SignalBuilders.
      WidgetsBinding.instance.addPostFrameCallback((_) => disposeAll());
    } on FlutterError {
      // Unit tests without a WidgetsBinding dispose synchronously.
      disposeAll();
    }
  }

  void togglePaused() {
    final next = !paused.value;
    paused.value = next;
    if (!next) unawaited(refresh());
  }

  void setFilterLevel(RuntimeLogLevel? level) => filterLevel.value = level;

  void setQuery(String value) => searchQuery.value = value;

  void clearQuery() {
    searchController.clear();
    searchQuery.value = '';
  }

  void setLogLevel(RuntimeLogLevel level) =>
      settings.behavior.setLogLevel(level);

  void setMaxEntries(int count) => settings.behavior.setMaxRuntimeLogs(count);

  void setPollInterval(Duration interval) =>
      settings.behavior.setRuntimeLogPollInterval(interval);

  void clear() {
    _clearEpoch++;
    final removed = _expanded.values.toList();
    _expanded.clear();
    entries.value = const [];
    dropped.value = false;
    _disposeDeferred(removed);

    final activeBackend = _backend.peek();
    _lastBackend = activeBackend;
    _clearedSeqByBackend[activeBackend] = _cursor;
    if (activeBackend.status.peek() == BackendStatus.ready) {
      final epoch = _clearEpoch;
      late final Future<void> op;
      op = _advanceClearedWatermark(activeBackend, epoch).whenComplete(() {
        if (identical(_clearing, op)) _clearing = null;
      });
      _clearing = op;
    }
  }

  Future<void> _advanceClearedWatermark(
    NetworkBackend activeBackend,
    int epoch,
  ) async {
    try {
      final snapshot = await activeBackend.drainRuntimeLogs(
        afterSeq: 0,
        limit: 0,
      );
      if (!identical(activeBackend, _lastBackend)) return;
      final previous = _clearedSeqByBackend[activeBackend] ?? 0;
      if (snapshot.latestSeq > previous) {
        _clearedSeqByBackend[activeBackend] = snapshot.latestSeq;
      }
      if (!_disposed && epoch == _clearEpoch) {
        _cursor = snapshot.latestSeq;
      }
    } catch (_) {
      // Keep the already-recorded cursor watermark on transient errors.
    }
  }

  static String formatLine(RuntimeLogEntry entry) =>
      '${entry.time.toIso8601String()} '
      '${entry.level.name.toUpperCase().padRight(5)} '
      '${entry.target}: ${entry.message}';

  /// Formats [visibleEntries] (oldest-first) as plain UTC log lines.
  String formatLogs() {
    final list = visibleEntries.peek().reversed;
    final buffer = StringBuffer();
    for (final entry in list) {
      buffer.writeln(formatLine(entry));
    }
    return buffer.toString();
  }

  Future<void> copyEntry(RuntimeLogEntry entry) =>
      _copyWithFeedback(formatLine(entry));

  Future<void> copyLogs() {
    final text = formatLogs();
    if (text.isEmpty) return Future.value();
    return _copyWithFeedback(text);
  }

  Future<void> _copyWithFeedback(String text) async {
    try {
      await _copyText(text);
      if (!_disposed) showMessage(l10n.value.runtimeLogsCopied);
    } catch (error) {
      if (!_disposed) showMessage(l10n.value.runtimeLogsCopyFailed('$error'));
    }
  }

  Future<void> exportLogs() async {
    if (_disposed || exporting.value) return;
    final text = formatLogs();
    if (text.isEmpty) return;
    exporting.value = true;
    try {
      final saved = await _saveFile(
        'yukari-easytier-runtime.log',
        text,
        mimeType: 'text/plain',
        dialogTitle: l10n.value.runtimeLogsExport,
      );
      if (saved && !_disposed) {
        showMessage(l10n.value.runtimeLogsExported);
      }
    } catch (error) {
      if (!_disposed) {
        showMessage(l10n.value.runtimeLogsExportFailed('$error'));
      }
    } finally {
      if (!_disposed) exporting.value = false;
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    for (final s in _expanded.values) {
      if (!s.disposed) s.dispose();
    }
    _expanded.clear();
    searchController.dispose();
    disposeSignals();
  }
}
