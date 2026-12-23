import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/models.dart';

import '../signals/instances.dart' as running;
import '../signals/locale.dart';
import '../signals/networks.dart' as stored;

/// Persists [next] for [id], hot-patches [backend] when [isRunning] returns
/// true, rolls back to [previous] on patch failure, and refreshes running
/// instances.
///
/// Errors are reported through [showMessage] unless [isDisposed] returns true.
Future<bool> persistAndHotPatchNetwork({
  required String id,
  required Network previous,
  required Network next,
  required NetworkBackend backend,
  required bool Function() isRunning,
  void Function(String message)? showMessage,
  bool Function()? isDisposed,
}) async {
  try {
    await stored.updateNetwork(id, next.copy());
  } catch (error) {
    if (!(isDisposed?.call() ?? false)) {
      showMessage?.call(l10n.value.controllerSave('$error'));
    }
    return false;
  }

  if (!isRunning()) return true;

  try {
    await backend.patchConfig(id, previous, next);
  } catch (error) {
    try {
      await stored.updateNetwork(id, previous.copy());
    } catch (_) {}
    if (!(isDisposed?.call() ?? false)) {
      showMessage?.call(
        l10n.value.controllerNetworkPatch(next.networkName, '$error'),
      );
    }
    return false;
  }

  try {
    await running.refreshInstances(backend);
  } catch (_) {}
  return true;
}
