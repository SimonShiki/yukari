import 'dart:async';

import 'package:signals/signals.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/bindings/easytier_ffi_native.dart' as native;
import 'package:yukari_core/models/models.dart';

import 'backend.dart' as backend_signals;
import 'settings.dart';

typedef NativeLoggerInitializer = void Function({
  required RuntimeLogLevel level,
  required bool emitPlatformSink,
});

/// Whether runtime logging is enabled (anything other than [RuntimeLogLevel.off]).
final ReadonlySignal<bool> runtimeLogsEnabled = computed(
  () => settings.behavior.logLevel.value != RuntimeLogLevel.off,
);

EffectCleanup? _runtimeLoggerEffect;

/// Initializes the native EasyTier runtime logger and keeps the active backend
/// synchronized with [settings.behavior.logLevel].
///
/// Calling it again replaces the previous sync effect so tests never stack
/// duplicate listeners.
void initRuntimeLogger({
  NativeLoggerInitializer? initNative,
  ReadonlySignal<RuntimeLogLevel>? logLevel,
  ReadonlySignal<NetworkBackend>? backend,
  ReadonlySignal<BackendStatus>? backendStatus,
  bool emitPlatformSink = true,
}) {
  disposeRuntimeLoggerSync();

  final levelSignal = logLevel ?? settings.behavior.logLevel;
  final backendSignal = backend ?? backend_signals.backend;
  final statusSignal = backendStatus ?? backend_signals.backendStatus;
  final initializer = initNative ?? native.initLogger;

  final initialLevel = levelSignal.peek();
  initializer(level: initialLevel, emitPlatformSink: emitPlatformSink);
  var skipInitialFfiSync = true;

  _runtimeLoggerEffect = effect(() {
    final level = levelSignal.value;
    final activeBackend = backendSignal.value;
    final status = statusSignal.value;
    final skip = skipInitialFfiSync;
    skipInitialFfiSync = false;
    if (status != BackendStatus.ready) return;
    // initNative just applied initialLevel to the in-process FFI logger.
    if (skip &&
        activeBackend.kind == BackendKind.ffi &&
        level == initialLevel) {
      return;
    }
    unawaited(_applyToBackend(activeBackend, level));
  });
}

Future<void> _applyToBackend(
  NetworkBackend activeBackend,
  RuntimeLogLevel level,
) async {
  try {
    await activeBackend.setLogLevel(level);
  } catch (_) {
    // Transient disconnect, disposal, or legacy daemon errors must not leak
    // unhandled async errors; the effect re-runs on reconnect or switch.
  }
}

/// Stops synchronizing [settings.behavior.logLevel] to the active backend.
void disposeRuntimeLoggerSync() {
  _runtimeLoggerEffect?.call();
  _runtimeLoggerEffect = null;
}
