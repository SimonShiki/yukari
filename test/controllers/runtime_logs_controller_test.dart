import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:yukari/controllers/settings/runtime_logs_controller.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/models.dart';

import '../fake_backend.dart';

void main() {
  test('drains incrementally, counts levels, searches, trims on maxEntries change, copies, and exports', () async {
    final backend = FakeBackend();
    final logLevel = signal(RuntimeLogLevel.info);
    final maxEntries = signal(10);
    final pollInterval = signal(const Duration(hours: 1));
    final messages = <String>[];
    String? copiedText;
    (String, String, String)? savedFile;

    final controller = RuntimeLogsController(
      showMessage: messages.add,
      backend: signal<NetworkBackend>(backend),
      logLevel: logLevel,
      maxEntries: maxEntries,
      pollInterval: pollInterval,
      copyText: (text) async => copiedText = text,
      saveFile: (name, content, {required mimeType, dialogTitle}) async {
        savedFile = (name, content, mimeType);
        return true;
      },
    );
    addTearDown(controller.dispose);
    controller.start();
    await pumpEventQueue();

    final first = backend.pushRuntimeLog(
      level: RuntimeLogLevel.info,
      target: 'CORE',
      message: 'started',
      timestampMs: DateTime.utc(2026, 1, 1, 12, 0, 0).millisecondsSinceEpoch,
    );
    final second = backend.pushRuntimeLog(
      level: RuntimeLogLevel.error,
      target: 'CORE::tun',
      message: 'tun failed',
      timestampMs: DateTime.utc(2026, 1, 1, 12, 0, 1).millisecondsSinceEpoch,
    );
    final third = backend.pushRuntimeLog(
      level: RuntimeLogLevel.warn,
      target: 'CORE::peer',
      message: 'peer retrying',
      timestampMs: DateTime.utc(2026, 1, 1, 12, 0, 2).millisecondsSinceEpoch,
    );

    await controller.refresh();
    expect(controller.entries.value, hasLength(3));
    expect(controller.visibleEntries.value.first, third);
    expect(controller.levelCounts.value, {
      RuntimeLogLevel.info: 1,
      RuntimeLogLevel.error: 1,
      RuntimeLogLevel.warn: 1,
    });

    controller.setQuery('tun');
    expect(controller.visibleEntries.value, [second]);
    controller.clearQuery();
    expect(controller.visibleEntries.value, hasLength(3));

    controller.setFilterLevel(RuntimeLogLevel.error);
    expect(controller.visibleEntries.value, [second]);

    await controller.copyEntry(first);
    expect(
      copiedText,
      allOf(contains('INFO'), contains('CORE'), contains('started')),
    );

    await controller.copyLogs();
    expect(
      copiedText,
      allOf(contains('ERROR'), contains('CORE::tun'), contains('tun failed')),
    );
    expect(copiedText, isNot(contains('started')));
    expect(messages.last, isNotEmpty);

    await controller.exportLogs();
    expect(savedFile?.$1, endsWith('.log'));
    expect(
      savedFile?.$2,
      allOf(contains('ERROR'), contains('CORE::tun'), contains('tun failed')),
    );
    expect(savedFile?.$3, 'text/plain');
    expect(messages.last, isNotEmpty);

    controller.toggleExpanded(first.seq);
    expect(controller.entryExpanded(first.seq).value, isTrue);

    maxEntries.value = 2;
    expect(controller.entries.value, [second, third]);
    expect(
      controller.entryExpanded(first.seq).value,
      isFalse,
      reason: 'evicted entry expansion state is cleaned up',
    );

    controller.setFilterLevel(null);
    controller.togglePaused();
    expect(controller.paused.value, isTrue);
    controller.togglePaused();
    expect(controller.paused.value, isFalse);

    controller.clear();
    expect(controller.entries.value, isEmpty);
    expect(controller.hasEntries.value, isFalse);
    expect(controller.dropped.value, isFalse);
  });

  test('drains past 200 entries on reopen and does not replay cleared logs after leaving', () async {
    final backend = FakeBackend();
    for (var i = 0; i < 450; i++) {
      backend.pushRuntimeLog(
        level: RuntimeLogLevel.trace,
        target: 'CORE::trace',
        message: 'old-$i',
      );
    }

    RuntimeLogsController makeController() => RuntimeLogsController(
      showMessage: (_) {},
      backend: signal<NetworkBackend>(backend),
      logLevel: signal(RuntimeLogLevel.error),
      maxEntries: signal(2000),
      pollInterval: signal(const Duration(hours: 1)),
    );

    final first = makeController();
    await first.refresh();
    expect(
      first.entries.value,
      hasLength(450),
      reason: 'catches up past the 200-entry single-page limit',
    );

    // Push an unread old trace entry right before clear to verify fast-forward.
    backend.pushRuntimeLog(
      level: RuntimeLogLevel.debug,
      target: 'CORE::debug',
      message: 'unread-before-clear',
    );
    first.clear();
    await pumpEventQueue();
    first.dispose();

    final reopened = makeController();
    addTearDown(reopened.dispose);
    await reopened.refresh();
    expect(
      reopened.entries.value,
      isEmpty,
      reason: 'cleared trace/debug entries must not replay on return',
    );

    final fresh = backend.pushRuntimeLog(
      level: RuntimeLogLevel.error,
      target: 'CORE::tun',
      message: 'new-error',
    );
    await reopened.refresh();
    expect(reopened.entries.value, [fresh]);
  });

  test('resets cursor when backend sequence resets after a restart', () async {
    final backend = _ResettableLogBackend();
    backend.pushRuntimeLog(
      level: RuntimeLogLevel.info,
      target: 'CORE',
      message: 'before-restart-1',
    );
    backend.pushRuntimeLog(
      level: RuntimeLogLevel.info,
      target: 'CORE',
      message: 'before-restart-2',
    );

    final first = RuntimeLogsController(
      showMessage: (_) {},
      backend: signal<NetworkBackend>(backend),
      logLevel: signal(RuntimeLogLevel.info),
      maxEntries: signal(2000),
      pollInterval: signal(const Duration(hours: 1)),
    );
    await first.refresh();
    first.clear();
    await pumpEventQueue();
    first.dispose();

    backend.simulateRestart();
    final afterRestart = backend.pushRuntimeLog(
      level: RuntimeLogLevel.error,
      target: 'CORE',
      message: 'after-restart',
    );

    final reopened = RuntimeLogsController(
      showMessage: (_) {},
      backend: signal<NetworkBackend>(backend),
      logLevel: signal(RuntimeLogLevel.error),
      maxEntries: signal(2000),
      pollInterval: signal(const Duration(hours: 1)),
    );
    addTearDown(reopened.dispose);
    await reopened.refresh();
    expect(reopened.entries.value, [afterRestart]);
  });

  test('clears entries on backend switch and sequence reset while open, reports copy/export errors, and tracks hasVisibleEntries', () async {
    final firstBackend = _ResettableLogBackend();
    final secondBackend = _ResettableLogBackend();
    final active = signal<NetworkBackend>(firstBackend);
    final messages = <String>[];
    var failCopy = false;
    var exportError = false;

    final controller = RuntimeLogsController(
      showMessage: messages.add,
      backend: active,
      logLevel: signal(RuntimeLogLevel.info),
      maxEntries: signal(2000),
      pollInterval: signal(const Duration(hours: 1)),
      copyText: (_) async {
        if (failCopy) throw StateError('clipboard denied');
      },
      saveFile: (_, _, {required mimeType, dialogTitle}) async {
        if (exportError) throw StateError('disk full');
        return false;
      },
    );
    addTearDown(controller.dispose);

    firstBackend.pushRuntimeLog(
      level: RuntimeLogLevel.info,
      target: 'CORE',
      message: 'old-backend',
    );
    await controller.refresh();
    expect(controller.entries.value, hasLength(1));
    expect(controller.hasVisibleEntries.value, isTrue);

    // Matching 0 rows disables hasVisibleEntries while hasEntries stays true.
    controller.setQuery('no-such-text');
    expect(controller.hasEntries.value, isTrue);
    expect(controller.hasVisibleEntries.value, isFalse);
    controller.clearQuery();

    // Copy & export error handling.
    failCopy = true;
    await controller.copyLogs();
    expect(messages.last, contains('clipboard denied'));

    exportError = true;
    await controller.exportLogs();
    expect(messages.last, contains('disk full'));

    // Backend switch clears old entries so seq values never collide.
    secondBackend.pushRuntimeLog(
      level: RuntimeLogLevel.error,
      target: 'SVC',
      message: 'new-backend-1',
    );
    secondBackend.pushRuntimeLog(
      level: RuntimeLogLevel.error,
      target: 'SVC',
      message: 'new-backend-2',
    );
    active.value = secondBackend;
    await controller.refresh();
    expect(controller.entries.value.map((e) => e.message), [
      'new-backend-1',
      'new-backend-2',
    ]);

    // In-place restart while open replaces old entries with seq 1 from new run.
    secondBackend.simulateRestart();
    secondBackend.pushRuntimeLog(
      level: RuntimeLogLevel.warn,
      target: 'SVC',
      message: 'restarted',
    );
    await controller.refresh();
    expect(controller.entries.value.map((e) => e.message), ['restarted']);
  });
}

final class _ResettableLogBackend extends FakeBackend {
  final _entries = <RuntimeLogEntry>[];
  int _seq = 0;

  @override
  RuntimeLogEntry pushRuntimeLog({
    RuntimeLogLevel level = RuntimeLogLevel.info,
    String target = 'CORE',
    String message = 'entry',
    int? timestampMs,
  }) {
    _seq++;
    final entry = RuntimeLogEntry(
      seq: _seq,
      timestampMs: timestampMs ?? 1700000000000,
      level: level,
      target: target,
      message: message,
    );
    _entries.add(entry);
    return entry;
  }

  void simulateRestart() {
    _entries.clear();
    _seq = 0;
  }

  @override
  Future<RuntimeLogBatch> drainRuntimeLogs({
    int afterSeq = 0,
    int limit = 200,
  }) async => RuntimeLogBatch(
    latestSeq: _seq,
    dropped: false,
    entries: limit <= 0
        ? const []
        : _entries.where((e) => e.seq > afterSeq).take(limit).toList(),
  );
}
