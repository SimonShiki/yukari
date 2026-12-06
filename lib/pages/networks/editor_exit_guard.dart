import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../widgets/dialog/confirm_dialog.dart';

/// Keys the exit guards are registered under.
///
/// `go_router` names a route's page after its matched location, which is what
/// `state.pageKey` carries in the frozen `lib/router.dart`; these mirror those
/// locations so a page can register its own guard while it is mounted.
const ValueKey<String> networksGuardKey = ValueKey<String>('/networks');

/// Key of the `/networks/edit/:id` route's page.
ValueKey<String> editorGuardKey(String id) =>
    ValueKey<String>('/networks/edit/$id');

/// Key of the editor the list page shows in its detail pane, which is a second
/// editor for the same network and so needs its own registration.
ValueKey<String> paneGuardKey(String id) =>
    ValueKey<String>('/networks#edit/$id');

/// Why leaving an editor is currently blocked.
enum EditorLeaveBlock { none, invalidInput, pendingChanges }

bool _never() => false;
void _noop() {}

final _guards =
    <
      Key,
      ({
        bool Function() invalid,
        bool Function() pending,
        void Function() onDiscard,
      })
    >{};

/// Registers the invalid-input, pending-changes, and discard callbacks of the
/// page (or pane) named [key].
void registerExitGuard(
  Key key,
  bool Function() hasInvalidInput, {
  bool Function() hasPendingChanges = _never,
  void Function() onDiscard = _noop,
}) => _guards[key] = (
  invalid: hasInvalidInput,
  pending: hasPendingChanges,
  onDiscard: onDiscard,
);

/// Forgets the check registered for [key].
void unregisterExitGuard(Key key) => _guards.remove(key);

/// Discards unapplied or invalid edits held by the editor named [key].
void discardExitGuard(Key key) => _guards[key]?.onDiscard();

/// Whether the page named [key] currently holds invalid input.
bool hasInvalidInput(Key key) {
  final guard = _guards[key];
  return guard != null && guard.invalid();
}

/// Whether the page named [key] currently holds unapplied changes to a running
/// network.
bool hasPendingChanges(Key key) {
  final guard = _guards[key];
  return guard != null && guard.pending();
}

/// Why leaving the editor named [key] is blocked, if at all.
EditorLeaveBlock editorLeaveBlock(Key key) {
  final guard = _guards[key];
  if (guard == null) return EditorLeaveBlock.none;
  if (guard.invalid()) return EditorLeaveBlock.invalidInput;
  if (guard.pending()) return EditorLeaveBlock.pendingChanges;
  return EditorLeaveBlock.none;
}

/// `go_router`'s exit guard: leaves silently, or asks before invalid or
/// unapplied changes are discarded.
Future<bool> confirmLeavingPage(BuildContext context, Key pageKey) async {
  final block = editorLeaveBlock(pageKey);
  if (block == EditorLeaveBlock.none) return true;
  final confirmed = await switch (block) {
    EditorLeaveBlock.none => Future.value(true),
    EditorLeaveBlock.invalidInput => confirmDiscardChanges(context),
    EditorLeaveBlock.pendingChanges => confirmDiscardPendingChanges(context),
  };
  if (confirmed) discardExitGuard(pageKey);
  return confirmed;
}

Future<bool> _confirmDiscard(
  BuildContext context, {
  required String title,
  required String message,
}) => showConfirmDialog(
  context,
  icon: Icons.warning_amber_rounded,
  title: title,
  message: message,
  confirmLabel: context.l10n.networkDiscard,
  cancelLabel: context.l10n.networkKeepEditing,
  destructive: true,
);

/// Asks whether invalid input may be discarded; true when the user discards,
/// false when it is kept (including a dismissed dialog).
Future<bool> confirmDiscardChanges(BuildContext context) => _confirmDiscard(
  context,
  title: context.l10n.networkDiscardTitle,
  message: context.l10n.networkDiscardDescription,
);

/// Asks whether unapplied changes to a running network may be discarded.
Future<bool> confirmDiscardPendingChanges(BuildContext context) =>
    _confirmDiscard(
      context,
      title: context.l10n.networkDiscardPendingTitle,
      message: context.l10n.networkDiscardPendingDescription,
    );
