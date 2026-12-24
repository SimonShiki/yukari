import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:signals/signals.dart';
import 'package:uuid/uuid.dart';

import '../../constants/builtin_bookmarks.dart';

import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/backend/privilege.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/utils/dns_name.dart';

import '../../signals/backend.dart' as backends;
import '../../signals/bookmarks.dart' as saved;
import '../../signals/instance_logs.dart';
import '../../signals/instances.dart' as running;
import '../../signals/locale.dart';
import '../../signals/networks.dart' as stored;
import '../../utils/acl_groups.dart';
import '../../utils/crypto_utils.dart';

import 'package:yukari_core/diagnostics/listener_conflicts.dart';
import 'package:yukari_core/utils/line_formats.dart';
import 'package:yukari_core/utils/network_config_patch.dart';

import '../network_persist.dart';
import 'network_tun_access.dart';

part 'editor_acl.dart';

part 'editor_apply.dart';

part 'editor_signals.dart';

part 'editor_lists.dart';

part 'editor_dns.dart';

/// Which of a network's two listener lists a list editor edits.
enum ListenerList { local, mapped }

/// Controller of the network editor: a deep working copy of one saved network,
/// saved after a short pause in accepted edits.
///
/// The fields bind small primitives of the copy through [select] rather than
/// the copy itself, so typing in one field rebuilds one segment. The
/// secure-mode and VPN-portal actions live in `editor_security.dart`.
class NetworkEditorController {
  NetworkEditorController({
    required this.id,
    required this.showMessage,
    ReadonlySignal<BackendKind>? backendKind,
    ReadonlySignal<NetworkBackend>? backend,
    ReadonlySignal<Map<String, Instance>>? runningInstances,
    this.showTunPermissionWarning,
    List<Bookmark>? sharedBookmarks,
  }) : backendKind = backendKind ?? backends.backendKind,
       _backend = backend ?? backends.backend,
       _runningInstances = runningInstances ?? running.instances,
       sharedBookmarks = sharedBookmarks ?? builtinBookmarks {
    working.value = stored.latestNetwork(id)?.copy();
    // Started eagerly, so every bound primitive follows the working copy.
    _stopFields = effect(() {
      final network = working.value;
      for (final field in _fields) {
        final next = network == null ? field.fallback : field.read(network);
        if (field.signal.peek() != next) field.signal.value = next;
      }
    });
    _stopBookmarks = effect(() {
      final savedBookmarks = saved.bookmarks.value;
      for (final entry in _bookmarkFields.entries) {
        final next = savedBookmarks.any(
          (bookmark) => sameNode(bookmark.node, entry.value.node),
        );
        if (entry.value.signal.peek() != next) entry.value.signal.value = next;
      }
    });
    var wasRunning = isRunning.peek();
    _stopRunningEffect = effect(() {
      final nowRunning = isRunning.value;
      if (wasRunning && !nowRunning && !applying.peek()) {
        final draft = working.peek();
        final current = stored.networks.peek()[id];
        if (draft != null && current != null && !draft.sameConfigAs(current)) {
          _scheduleSave(draft);
        }
      }
      wasRunning = nowRunning;
    });
  }

  /// Key of the network in the saved network collection.
  final String id;

  /// Reports a failed save; the edit on screen stays.
  final void Function(String message) showMessage;

  /// Explains missing TUN privileges before restarting a running network.
  final Future<void> Function(Network network)? showTunPermissionWarning;

  final ReadonlySignal<NetworkBackend> _backend;
  final ReadonlySignal<Map<String, Instance>> _runningInstances;

  /// Active backend used by this editor (shared with child pages such as ACL).
  NetworkBackend get activeBackend => _backend.peek();

  /// Whether this platform and build can run the background service.
  bool get serviceSupported => backends.serviceControl.supported;

  /// Running instance map observed by child pages such as the ACL editor.
  ReadonlySignal<Map<String, Instance>> get runningInstances =>
      _runningInstances;

  /// A deep, independent copy of the saved network, or null for an unknown id.
  final Signal<Network?> working = signal(null);

  /// Whether the saved network is gone, so the page shows "not found".
  ///
  /// It follows the saved collection rather than [working], which keeps the
  /// copy it was given when the network is deleted elsewhere.
  ///
  /// Evaluated untracked when first read: a page builder that made it
  /// evaluate would count its read of the collection as the builder's own,
  /// and rebuild the whole page on the next save.
  late final ReadonlySignal<bool> missing = computed(
    () => !stored.networks.value.containsKey(id),
  )..peek();

  /// The active backend's kind, so backend-aware editor sections can update.
  final ReadonlySignal<BackendKind> backendKind;

  /// Whether a save-and-restart operation is currently in flight.
  final Signal<bool> applying = signal(false);

  /// Bumped when [discard] resets the working copy so form fields remount.
  final Signal<int> resetRevision = signal(0);

  final Signal<bool> _basicValid = signal(true);
  final Signal<bool> _advancedValid = signal(true);

  /// Whether each tab's form is valid, as of its latest re-reading.
  ReadonlySignal<bool> get basicValid => _basicValid;
  ReadonlySignal<bool> get advancedValid => _advancedValid;

  /// Records the latest form validation results for the page's exit guards.
  void setFormValidity({required bool basic, required bool advanced}) {
    if (_disposed) return;
    _basicValid.value = basic;
    _advancedValid.value = advanced;
  }

  /// Watches model changes that can flip form validity without touching field
  /// text (e.g. a flag enabling a previously-invalid field). Returns a disposer.
  void Function() watchValidityInputs(void Function() onChanged) => effect(() {
    working.value;
    resetRevision.value;
    onChanged();
  });

  /// Whether this network is currently running.
  late final ReadonlySignal<bool> isRunning = computed(
    () => _runningInstances.value.containsKey(id),
  )..peek();

  /// Status of this network's running instance, isolated so unrelated polling
  /// updates do not recompute [pendingApplyKind].
  late final ReadonlySignal<InstanceStatus?> _instanceStatus = computed(
    () => _runningInstances.value[id]?.status,
  )..peek();

  /// Whether edits to a running network are staged and waiting to be applied.
  late final ReadonlySignal<bool> hasPendingChanges = computed(() {
    if (!isRunning.value) return false;
    final draft = working.value;
    final current = stored.networks.value[id];
    if (draft == null || current == null) return false;
    return !draft.sameConfigAs(current);
  })..peek();

  /// How the currently staged edits can be applied to the running instance.
  late final ReadonlySignal<NetworkApplyKind> pendingApplyKind = computed(() {
    if (!isRunning.value) return NetworkApplyKind.none;
    final draft = working.value;
    final current = stored.networks.value[id];
    if (draft == null || current == null) return NetworkApplyKind.none;
    final plan = planNetworkConfigPatch(current, draft);
    if (plan.kind == NetworkApplyKind.none ||
        plan.kind == NetworkApplyKind.localOnly) {
      return plan.kind;
    }
    if (_instanceStatus.value != InstanceStatus.running) {
      return NetworkApplyKind.restartRequired;
    }
    return plan.kind;
  })..peek();

  /// Whether staged edits can be applied without restarting the network.
  ///
  /// Locked to [_applyingHot] while [applying] is true so persisting the draft
  /// does not flicker the bar label before the apply finishes.
  late final ReadonlySignal<bool> canHotApply = computed(() {
    if (applying.value) return _applyingHot;
    final kind = pendingApplyKind.value;
    return kind == NetworkApplyKind.localOnly ||
        kind == NetworkApplyKind.hotPatch;
  })..peek();

  /// Whether the floating restart toolbar should be shown.
  late final ReadonlySignal<bool> showRestartBar = computed(
    () => !missing.value && (applying.value || hasPendingChanges.value),
  )..peek();

  late final startupSupported = computed(
    () => !Platform.isAndroid || backendKind.value == BackendKind.service,
  );

  late final bool canCaptureBroadcasts = canCaptureRawPackets();

  /// The initial peers, so the peer rows rebuild only when a peer changes.
  late final Signal<List<Node>> nodes = signal(
    working.value?.nodes ?? const [],
  );

  /// The listeners, and the mapped listeners, for their list editors.
  late final Signal<List<String>> listeners = signal(
    working.value?.listeners ?? const [],
  );
  late final Signal<List<Uri>> mappedListeners = signal(
    working.value?.mappedListeners ?? const [],
  );

  /// The static Magic DNS zones, for the static DNS zone editor.
  late final Signal<List<DnsZone>> dnsZones = signal(
    working.value?.dns?.zones ?? const [],
  );

  /// Declared ACL group names, shared as suggestions with linked editors.
  late final Signal<List<String>> aclDeclaredGroups = signal(
    declaredAclGroupsOf(working.value?.acl),
  );

  /// VPN portal WireGuard clients.
  late final Signal<List<VpnPortalClient>> vpnPortalClients = signal(
    List.unmodifiable(working.value?.vpnPortal?.clients ?? const []),
  );

  final _fields = <_FieldSignal<Object?>>[];
  final _selects = <String, ReadonlySignal<Object?>>{};
  final _bookmarkFields = <Uri, _NodeFlag>{};
  bool _applyingHot = false;
  bool _disposed = false;

  /// Pushes every bound primitive, but only when its own value changed.
  ///
  /// A `computed` would notify on every change of the working copy, whatever
  /// its value, so each field gets a plain signal that is written only on a
  /// real change: a keystroke then rebuilds one segment (AGENTS.md § 2).
  late final void Function() _stopFields;

  /// The same push for the peer rows' bookmark flags.
  late final void Function() _stopBookmarks;

  /// Flushes staged edits if the network stops externally while editing.
  late final void Function() _stopRunningEffect;

  /// The name the app bar shows; one primitive, so only the title rebuilds.
  ReadonlySignal<String> get name => select('name', (n) => n.networkName, '');

  /// Whether this controller has been disposed.
  bool get isDisposed => _disposed;

  /// The other networks' names, which this one's name may not repeat.
  Iterable<String> get otherNames => stored.networkNames(exceptId: id);

  /// The bundled shared nodes, which the empty-peers notice offers.
  ///
  /// Injectable, so the notice's "no public nodes" branch is reachable.
  final List<Bookmark> sharedBookmarks;

  /// The bookmarks a peer can be picked from: the shared nodes, then the
  /// user's own.
  List<Bookmark> get pickableBookmarks => [
    ...sharedBookmarks,
    ...saved.bookmarks.value,
  ];

  /// Applies [change] to an independent draft, updates bound fields, and
  /// schedules its save after a pause in edits unless the network is running.
  void update(void Function(Network) change) {
    if (_disposed) return;
    final current = working.value;
    if (current == null) return;
    final next = current.copy();
    change(next);
    next.updatedAt = DateTime.now().toUtc();
    working.value = next;
    if (isRunning.peek()) {
      stored.discardNetworkEdit(id);
      return;
    }
    _scheduleSave(next);
  }

  void _scheduleSave(Network next) {
    stored.scheduleNetworkEdit(
      id,
      next,
      onError: (error) {
        if (!_disposed) showMessage(l10n.value.controllerSave('$error'));
      },
    );
  }

  /// Fills the optional network secret with a fresh random one.
  void generateSecret() => update((n) => n.networkSecret = generateSecretKey());

  /// Saves [node] as a bookmark, or removes the bookmark that covers it.
  Future<void> toggleBookmark(Node node) async {
    final existing = saved.bookmarkFor(node);
    try {
      if (existing == null) {
        await saved.addBookmark(
          Bookmark(id: const Uuid().v4(), node: node.copy(), name: node.name),
        );
        showMessage(l10n.value.bookmarksSaved);
      } else {
        await saved.deleteBookmark(existing.id);
        showMessage(l10n.value.bookmarksRemoved);
      }
    } catch (error) {
      showMessage(l10n.value.bookmarksSaveFailed('$error'));
    }
  }

  void dispose() {
    if (_disposed) return;
    unawaited(flush());
    _disposed = true;
    startupSupported.dispose();
    _stopFields();
    _stopBookmarks();
    _stopRunningEffect();
    for (final field in _fields) {
      field.signal.dispose();
    }
    _fields.clear();
    _selects.clear();
    for (final flag in _bookmarkFields.values) {
      flag.signal.dispose();
    }
    _bookmarkFields.clear();
    for (final signal in <ReadonlySignal<Object?>>[
      working,
      missing,
      applying,
      resetRevision,
      _basicValid,
      _advancedValid,
      isRunning,
      _instanceStatus,
      hasPendingChanges,
      pendingApplyKind,
      canHotApply,
      showRestartBar,
      nodes,
      listeners,
      mappedListeners,
      dnsZones,
      aclDeclaredGroups,
      vpnPortalClients,
    ]) {
      signal.dispose();
    }
  }

  /// Saves accepted edits immediately and waits for their writes.
  Future<bool> flush() => stored.flushNetworkEdits(id);
}
