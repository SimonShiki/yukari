import 'dart:async';
import 'dart:ffi';

import 'package:meta/meta.dart' show visibleForTesting;

import '../bindings/easytier_ffi_native.dart' as native;

/// Function signature used to register or clear the native event callback.
typedef NativeEventCallbackRegistrar = void Function(
  Pointer<NativeFunction<Void Function()>> callback,
);

/// Bridges EasyTier's native event callback to a broadcast Dart [Stream] via
/// [NativeCallable.listener], registering lazily only while listeners exist.
final class FfiEventNotifier {
  FfiEventNotifier({NativeEventCallbackRegistrar? registerCallback})
    : _registerCallback = registerCallback ?? native.setEventCallback {
    _controller = StreamController<void>.broadcast(
      onListen: _attach,
      onCancel: _detach,
    );
  }

  /// Process-wide notifier shared by every [FfiBackend] instance.
  static final FfiEventNotifier shared = FfiEventNotifier();

  final NativeEventCallbackRegistrar _registerCallback;
  late final StreamController<void> _controller;
  NativeCallable<Void Function()>? _callable;

  /// Emits whenever any native instance starts, stops, or emits an event.
  Stream<void> get changes => _controller.stream;

  /// Whether the native callback is currently registered.
  @visibleForTesting
  bool get isAttached => _callable != null;

  void _attach() {
    if (_callable != null) return;
    final callable = NativeCallable<Void Function()>.listener(_onNativeEvent)
      ..keepIsolateAlive = false;
    try {
      _registerCallback(callable.nativeFunction);
      _callable = callable;
    } catch (_) {
      callable.close();
      rethrow;
    }
  }

  void _detach() {
    final callable = _callable;
    if (callable == null) return;
    _callable = null;
    try {
      // Unregister before closing so no native thread invokes a freed stub.
      _registerCallback(nullptr);
    } finally {
      callable.close();
    }
  }

  void _onNativeEvent() {
    if (!_controller.isClosed && _controller.hasListener) {
      _controller.add(null);
    }
  }
}
