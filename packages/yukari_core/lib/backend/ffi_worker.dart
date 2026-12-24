import 'dart:async';
import 'dart:isolate';

/// Runs blocking FFI calls sequentially on one lazily-spawned persistent
/// worker isolate, avoiding per-call `Isolate.run` overhead.
///
/// Tasks passed to [run] or [runWith] must be sendable across isolates (use
/// top-level functions or static methods to avoid capturing `this`).
final class FfiWorker {
  bool _disposed = false;
  Future<void>? _disposing;
  Future<SendPort>? _starting;
  Isolate? _isolate;
  SendPort? _sendPort;
  ReceivePort? _receivePort;
  ReceivePort? _exitPort;
  Completer<void>? _exited;
  int _nextId = 0;
  final Map<int, Completer<Object?>> _pending = {};

  /// Executes [task] on the worker isolate and returns its result.
  Future<R> run<R>(R Function() task) async {
    if (_disposed) throw StateError('FfiWorker disposed');
    final sendPort = await _ensureStarted();
    if (_disposed) throw StateError('FfiWorker disposed');
    final id = _nextId++;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    try {
      sendPort.send((id, task));
    } catch (error, stackTrace) {
      _pending.remove(id);
      completer.completeError(error, stackTrace);
    }
    return (await completer.future) as R;
  }

  /// Executes top-level or static [fn] with [arg] on the worker isolate.
  Future<R> runWith<R, A>(R Function(A) fn, A arg) => run<R>(_bind(fn, arg));

  /// Gracefully shuts down the worker isolate and fails any pending calls.
  Future<void> dispose() {
    if (_disposed) return _disposing ?? Future<void>.value();
    _disposed = true;
    return _disposing = _shutdown();
  }

  Future<SendPort> _ensureStarted() {
    if (_sendPort case final port?) return Future<SendPort>.value(port);
    return _starting ??= _spawn();
  }

  Future<SendPort> _spawn() async {
    final receivePort = ReceivePort();
    final exitPort = ReceivePort();
    final ready = Completer<SendPort>();
    final exited = Completer<void>();
    _receivePort = receivePort;
    _exitPort = exitPort;
    _exited = exited;

    receivePort.listen((Object? message) {
      if (message is SendPort) {
        _sendPort = message;
        if (!ready.isCompleted) ready.complete(message);
        return;
      }
      if (message is (int, bool, Object?, String?)) {
        final (id, ok, payload, stackText) = message;
        final completer = _pending.remove(id);
        if (completer == null || completer.isCompleted) return;
        if (ok) {
          completer.complete(payload);
        } else {
          final error = payload ?? StateError('Unknown FFI worker error');
          final stack = stackText == null
              ? null
              : StackTrace.fromString(stackText);
          completer.completeError(error, stack);
        }
      }
    });

    exitPort.listen((Object? _) {
      if (!exited.isCompleted) exited.complete();
      _handleUnexpectedExit(ready, receivePort, exitPort);
    });

    try {
      _isolate = await Isolate.spawn<SendPort>(
        _workerEntry,
        receivePort.sendPort,
        onExit: exitPort.sendPort,
        debugName: 'yukari_ffi_worker',
      );
      return await ready.future;
    } catch (error, stackTrace) {
      _isolate?.kill(priority: Isolate.immediate);
      _clearPorts(receivePort, exitPort);
      if (!ready.isCompleted) ready.completeError(error, stackTrace);
      rethrow;
    }
  }

  void _handleUnexpectedExit(
    Completer<SendPort> ready,
    ReceivePort receivePort,
    ReceivePort exitPort,
  ) {
    if (_disposed) return;
    _clearPorts(receivePort, exitPort);
    final error = StateError('FFI worker isolate exited unexpectedly');
    if (!ready.isCompleted) ready.completeError(error);
    _failPending(error);
  }

  Future<void> _shutdown() async {
    final starting = _starting;
    if (starting != null) {
      try {
        await starting;
      } catch (_) {
        // Spawn failed or exited before completing; finish cleanup below.
      }
    }
    final port = _sendPort;
    final isolate = _isolate;
    final exited = _exited;
    final receivePort = _receivePort;
    final exitPort = _exitPort;

    if (port != null) {
      try {
        port.send(null);
      } catch (_) {
        // Isolate may already be gone.
      }
    }
    if (exited != null && !exited.isCompleted) {
      try {
        await exited.future.timeout(const Duration(seconds: 2));
      } on TimeoutException {
        isolate?.kill(priority: Isolate.immediate);
      }
    }
    if (receivePort != null && exitPort != null) {
      _clearPorts(receivePort, exitPort);
    }
    _failPending(StateError('FfiWorker disposed'));
  }

  void _clearPorts(ReceivePort receivePort, ReceivePort exitPort) {
    if (identical(_receivePort, receivePort)) {
      _receivePort = null;
      _exitPort = null;
      _isolate = null;
      _sendPort = null;
      _starting = null;
      _exited = null;
    }
    receivePort.close();
    exitPort.close();
  }

  void _failPending(Object error) {
    if (_pending.isEmpty) return;
    final pending = _pending.values.toList(growable: false);
    _pending.clear();
    for (final completer in pending) {
      if (!completer.isCompleted) completer.completeError(error);
    }
  }
}

R Function() _bind<R, A>(R Function(A) fn, A arg) => () => fn(arg);

void _workerEntry(SendPort mainPort) {
  final inbox = ReceivePort();
  mainPort.send(inbox.sendPort);
  inbox.listen((Object? message) {
    if (message == null) {
      inbox.close();
      return;
    }
    final (id, task) = message as (int, Object? Function());
    try {
      final result = task();
      mainPort.send((id, true, result, null));
    } catch (error, stackTrace) {
      final stackText = stackTrace.toString();
      try {
        mainPort.send((id, false, error, stackText));
      } catch (_) {
        mainPort.send((id, false, StateError('$error'), stackText));
      }
    }
  });
}
