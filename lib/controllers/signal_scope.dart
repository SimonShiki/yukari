import 'package:signals/signals.dart';

/// Owns the signals and subscriptions created by a controller.
mixin SignalScope {
  final _cleanups = <void Function()>[];
  final _signalDisposers = <void Function()>[];

  Signal<T> own<T>(T value) => _track(signal<T>(value));

  /// Creates a controller-owned computed signal.
  ///
  /// When [equals] is provided, the previous value instance is retained
  /// whenever `equals(previous, next)` holds, so downstream subscribers see an
  /// unchanged reference without maintaining separate `_last*` cache fields.
  Computed<T> derive<T>(
    T Function() compute, {
    bool Function(T a, T b)? equals,
  }) {
    if (equals == null) return _track(computed<T>(compute));
    var hasPrevious = false;
    late T previous;
    return _track(
      computed<T>(() {
        final next = compute();
        if (hasPrevious && equals(previous, next)) return previous;
        hasPrevious = true;
        return previous = next;
      }),
    );
  }

  S _track<S extends ReadonlySignal<Object?>>(S signal) {
    _signalDisposers.add(signal.dispose);
    return signal;
  }

  void addCleanup(void Function() cleanup) => _cleanups.add(cleanup);

  void disposeSignals() {
    for (final cleanup in _cleanups.reversed) {
      cleanup();
    }
    _cleanups.clear();
    for (final dispose in _signalDisposers.reversed) {
      dispose();
    }
    _signalDisposers.clear();
  }
}
