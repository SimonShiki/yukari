import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:signals/signals.dart';

import '../models/available_update.dart';
import '../updates/app_channel.dart';
import '../updates/update_checker.dart';
import 'locale.dart';
import 'settings.dart';

/// The newer stable release discovered in this session, if any.
final availableUpdate = signal<AvailableUpdate?>(null);

/// Version temporarily dismissed for the current app session ("Later").
final dismissedUpdateVersion = signal<String?>(null);

/// The update shown in the Home banner, or null when none should prompt.
final pendingUpdateBanner = computed<AvailableUpdate?>(() {
  final update = availableUpdate.value;
  if (update == null || update.version == dismissedUpdateVersion.value) {
    return null;
  }
  return update;
});

bool _autoCheckedThisSession = false;

/// Starts the one-shot startup update check when opted in on a stable build.
///
/// Errors are swallowed silently so offline or flaky launches never interrupt
/// the user.
Future<void> startAutoUpdateCheck({
  UpdateChecker? checker,
  bool? isStableBuild,
}) async {
  if (_autoCheckedThisSession) return;
  if (!settings.behavior.autoCheckUpdates.value) return;
  if (!(isStableBuild ?? isStableReleaseBuild)) return;
  _autoCheckedThisSession = true;
  await _runCheck(checker ?? UpdateChecker());
}

/// Runs an explicit user-triggered update check and updates [availableUpdate]
/// when a newer stable release is found.
Future<UpdateCheckResult> checkForUpdatesNow({UpdateChecker? checker}) async {
  final result = await (checker ?? UpdateChecker()).check(
    locale: appLocale.value,
  );
  if (result is UpdateCheckAvailable) {
    batch(() {
      availableUpdate.value = result.update;
      dismissedUpdateVersion.value = null;
    });
  }
  return result;
}

/// Hides [version] for the rest of this session.
void dismissUpdateForSession(String version) {
  dismissedUpdateVersion.value = version;
}

Future<void> _runCheck(UpdateChecker checker) async {
  final result = await checker.check(locale: appLocale.value);
  if (result is UpdateCheckAvailable) {
    availableUpdate.value = result.update;
  }
}

@visibleForTesting
void resetUpdateSignalsForTest() {
  _autoCheckedThisSession = false;
  availableUpdate.value = null;
  dismissedUpdateVersion.value = null;
}
