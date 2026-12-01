import 'package:signals/signals.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/storage/app_proxy_store.dart';

AppProxyStore? _store;
final Signal<AppProxyConfig> _saved = signal(const AppProxyConfig());
final Signal<AppProxyConfig?> _draft = signal(null);
final Signal<bool> _applying = signal(false);

/// The persisted Android per-app proxy configuration.
ReadonlySignal<AppProxyConfig> get savedAppProxyConfig => _saved;

/// The effective configuration shown in the UI (draft if pending, else saved).
final ReadonlySignal<AppProxyConfig> appProxyConfig = computed(
  () => _draft.value ?? _saved.value,
);

/// Whether there are unsaved changes waiting for a VPN restart.
final ReadonlySignal<bool> appProxyHasPendingChanges = computed(
  () => _draft.value != null && _draft.value != _saved.value,
);

/// Whether a save-and-restart operation is currently in flight.
ReadonlySignal<bool> get appProxyApplying => _applying;

/// Loads the saved config from [store], or resets to defaults when null.
Future<void> initAppProxy(AppProxyStore? store) async {
  _store = store;
  _draft.value = null;
  _applying.value = false;
  _saved.value = store == null ? const AppProxyConfig() : await store.load();
}

/// Changing per-app proxy requires rebuilding the Android VPN when running in
/// App mode; Service mode applies root policy routing immediately.
bool appProxyRequiresRestart({
  required BackendKind kind,
  required bool hasRunningNetworks,
}) => kind == BackendKind.ffi && hasRunningNetworks;

/// Updates the per-app proxy config: stages as a draft when a VPN restart is
/// required, or persists and applies immediately otherwise.
Future<void> updateAppProxy(
  AppProxyConfig next, {
  required NetworkBackend activeBackend,
  required bool hasRunningNetworks,
}) async {
  if (appProxyRequiresRestart(
    kind: activeBackend.kind,
    hasRunningNetworks: hasRunningNetworks,
  )) {
    _draft.value = next == _saved.peek() ? null : next;
    return;
  }
  final previous = _saved.peek();
  _draft.value = null;
  _saved.value = next;
  try {
    await _store?.save(next);
    await activeBackend.applyAppProxy(next);
  } catch (_) {
    _saved.value = previous;
    rethrow;
  }
}

/// Discards staged per-app proxy changes without touching the saved config.
void discardAppProxyChanges() {
  _draft.value = null;
}

/// Persists staged changes and applies them to [activeBackend] (rebuilding the
/// Android VPN if needed).
Future<void> saveAndRestartAppProxy(NetworkBackend activeBackend) async {
  if (_applying.peek()) return;
  final next = _draft.peek();
  if (next == null || next == _saved.peek()) {
    _draft.value = null;
    return;
  }
  final previous = _saved.peek();
  _applying.value = true;
  try {
    await _store?.save(next);
    _saved.value = next;
    _draft.value = null;
    try {
      await activeBackend.applyAppProxy(next);
    } catch (_) {
      _saved.value = previous;
      _draft.value = next;
      try {
        await _store?.save(previous);
      } catch (_) {}
      rethrow;
    }
  } finally {
    _applying.value = false;
  }
}
