import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:yukari/signals/runtime_logger.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/models.dart';

import '../fake_backend.dart';

void main() {
  tearDown(disposeRuntimeLoggerSync);

  test('initializes native logger and syncs logLevel changes when backend is ready', () async {
    final level = signal(RuntimeLogLevel.warn);
    final first = FakeBackend();
    final activeBackend = signal<NetworkBackend>(first);
    final status = signal(BackendStatus.connecting);
    final inits = <(RuntimeLogLevel, bool)>[];

    initRuntimeLogger(
      initNative: ({required level, required emitPlatformSink}) {
        inits.add((level, emitPlatformSink));
      },
      logLevel: level,
      backend: activeBackend,
      backendStatus: status,
      emitPlatformSink: false,
    );
    await pumpEventQueue();

    expect(inits, [(RuntimeLogLevel.warn, false)]);
    expect(
      first.logLevels,
      isEmpty,
      reason: 'does not send while backend is connecting',
    );

    status.value = BackendStatus.ready;
    await pumpEventQueue();
    expect(first.logLevels, [RuntimeLogLevel.warn]);

    level.value = RuntimeLogLevel.debug;
    await pumpEventQueue();
    expect(first.logLevels, [RuntimeLogLevel.warn, RuntimeLogLevel.debug]);

    status.value = BackendStatus.unavailable;
    level.value = RuntimeLogLevel.trace;
    await pumpEventQueue();
    expect(first.logLevels, [RuntimeLogLevel.warn, RuntimeLogLevel.debug]);

    status.value = BackendStatus.ready;
    await pumpEventQueue();
    expect(first.logLevels, [
      RuntimeLogLevel.warn,
      RuntimeLogLevel.debug,
      RuntimeLogLevel.trace,
    ]);

    final second = FakeBackend();
    activeBackend.value = second;
    await pumpEventQueue();
    expect(second.logLevels, [RuntimeLogLevel.trace]);
  });

  test(
    'skips redundant initial FFI sync, tolerates errors, and disposes cleanly',
    () async {
      final level = signal(RuntimeLogLevel.info);
      final first = FakeBackend()..setLogLevelError = StateError('boom');
      final activeBackend = signal<NetworkBackend>(first);
      final status = signal(BackendStatus.ready);
      final inits = <RuntimeLogLevel>[];

      initRuntimeLogger(
        initNative: ({required level, required emitPlatformSink}) {
          inits.add(level);
        },
        logLevel: level,
        backend: activeBackend,
        backendStatus: status,
      );
      await pumpEventQueue();
      expect(inits, [RuntimeLogLevel.info]);
      expect(
        first.logLevels,
        isEmpty,
        reason: 'initNative already applied info',
      );

      final second = FakeBackend();
      final secondBackend = signal<NetworkBackend>(second);
      initRuntimeLogger(
        initNative: ({required level, required emitPlatformSink}) {
          inits.add(level);
        },
        logLevel: level,
        backend: secondBackend,
        backendStatus: status,
      );
      await pumpEventQueue();
      expect(second.logLevels, isEmpty);

      first.setLogLevelError = null;
      level.value = RuntimeLogLevel.error;
      await pumpEventQueue();
      expect(first.logLevels, isEmpty, reason: 'old effect was disposed');
      expect(second.logLevels, [RuntimeLogLevel.error]);

      disposeRuntimeLoggerSync();
      level.value = RuntimeLogLevel.debug;
      await pumpEventQueue();
      expect(second.logLevels, [
        RuntimeLogLevel.error,
      ], reason: 'disposed effect stops syncing subsequent level changes');
    },
  );
}
