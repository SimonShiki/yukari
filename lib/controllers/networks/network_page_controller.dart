import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:path/path.dart' as p;
import 'package:signals/signals.dart';
import 'package:uuid/uuid.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/bindings/easytier_ffi_native.dart' show parseConfig;
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/utils/easytier_config_parser.dart';
import 'package:yukari_core/utils/easytier_config_serializer.dart';

import '../../l10n/l10n.dart';
import '../../models/network_card_data.dart';
import '../../share/share_document.dart';
import '../../share/share_routes.dart';
import '../../signals/backend.dart' as backends;
import '../../signals/instance_logs.dart';
import '../../signals/instances.dart' as running;
import '../../signals/locale.dart';
import '../../signals/networks.dart' as saved;
import '../../utils/file_read.dart';
import '../../utils/file_save.dart';
import '../../utils/optimistic_store.dart';
import '../../utils/validator.dart';
import '../multi_selection.dart';
import '../share_selection.dart';
import '../signal_scope.dart';
import 'network_instance_controller.dart';
import 'network_tun_access.dart';

export 'network_creator_controller.dart';

part 'network_page_actions.dart';
part 'network_page_delete.dart';
part 'network_page_export.dart';
part 'network_page_import.dart';
part 'network_page_refresh.dart';

/// Where a network is in the middle of a start or stop request.
enum NetworkTransition { starting, stopping, failed }

/// Navigates: to the absolute [route] when [id] is null, else to the named
/// [route] with that network [id].
typedef NetworkNavigator = void Function(String route, String? id);

/// A config file the user picked to import.
class PickedConfig {
  const PickedConfig({required this.name, required this.content});

  /// File name, as a failed import reports it.
  final String name;

  /// The file's TOML content.
  final String content;
}

bool _never() => false;
Future<bool> _alwaysAllow() async => true;

/// Controller of the networks list, and of the editor it shows beside it on
/// wide windows.
///
/// It owns the signals the page reads as a small primitive ([refreshing],
/// [refreshError], a transition per id in [transitions]) and derives the row
/// data the list binds in [cards]. The running instances and whether the
/// backend answered come from the shared [instances] store, which every page
/// sees. The actions the page invokes live in `network_page_actions.dart`.
class NetworkPageController with SignalScope {
  NetworkPageController({
    required this.navigate,
    required this.showMessage,
    required this.confirmDelete,
    required this.showTunPermissionWarning,
    this._backend,
    this.pushRoute,
    bool Function()? isWide,
    bool Function()? invalidInput,
    Future<bool> Function()? confirmDiscardDialog,
    bool Function()? pendingChanges,
    Future<bool> Function()? confirmDiscardPendingDialog,
    this._pickConfig,
    this._saveExportFile,
    this._validateConfig,
  }) : isWide = isWide ?? _never,
       invalidInput = invalidInput ?? _never,
       confirmDiscardDialog = confirmDiscardDialog ?? _alwaysAllow,
       pendingChanges = pendingChanges ?? _never,
       confirmDiscardPendingDialog =
           confirmDiscardPendingDialog ?? _alwaysAllow {
    addCleanup(
      effect(() {
        final current = running.instances.value;
        final next = _summarizeInstances(current);
        if (!_sameInstanceSummaries(_instanceSummaries.peek(), next)) {
          _instanceSummaries.value = next;
        }
        untracked(() => _dropResolved(current));
      }),
    );
    addCleanup(
      effect(() {
        final next = saved.networks.value.keys.toList(growable: false);
        if (!listEquals(_selectableIds.peek(), next)) {
          _selectableIds.value = next;
        }
      }),
    );
  }

  final NetworkNavigator navigate;
  final void Function(String message) showMessage;

  /// Asks before [networks] are deleted: one question for the whole batch, so
  /// a single delete and a selection are confirmed the same way.
  final Future<bool> Function(List<Network> networks) confirmDelete;
  final Future<void> Function(Network network) showTunPermissionWarning;

  /// Opens an absolute route above the shell, so its back button returns to
  /// this page. Defaults to [navigate]; the page points it at `context.push`.
  final void Function(String route)? pushRoute;

  /// Whether the list is showing beside a detail pane, so its rows act on the
  /// pane instead of navigating. The page injects this from its layout.
  final bool Function() isWide;

  /// A backend to use instead of the app's active one, for tests.
  final NetworkBackend? _backend;

  /// Whether the editor the list would leave holds invalid input. The page
  /// looks the editor's live form up.
  final bool Function() invalidInput;

  /// Asks the user before invalid input is discarded; the page shows the
  /// dialog. Defaults to allowing every change.
  final Future<bool> Function() confirmDiscardDialog;

  /// Whether the editor the list would leave holds unapplied changes for a
  /// running network.
  final bool Function() pendingChanges;

  /// Asks the user before unapplied changes to a running network are
  /// discarded; the page shows the dialog. Defaults to allowing every change.
  final Future<bool> Function() confirmDiscardPendingDialog;

  /// Picks a config file to import, for tests. Null uses the file picker.
  final Future<PickedConfig?> Function()? _pickConfig;

  /// Writes an exported config, for tests. Null uses the save dialog; it
  /// returns false when the user cancelled the dialog.
  final Future<bool> Function(String name, String content)? _saveExportFile;

  /// Validates a config before it is parsed, for tests. Null uses EasyTier.
  final void Function(String config)? _validateConfig;

  /// Running instances, keyed by network id, from the shared store.
  ReadonlySignal<Map<String, Instance>> get instances => running.instances;

  /// Per-network status projection deduplicated from [instances] so peer
  /// traffic/latency/event polls do not rebuild the network cards list.
  late final Signal<Map<String, _InstanceSummary>> _instanceSummaries = own(
    const {},
  );

  /// Start/stop requests that have not settled yet, keyed by network id.
  late final Signal<Map<String, NetworkTransition>> transitions = own(const {});

  /// Ids whose deletion is in progress.
  late final Signal<Set<String>> deleting = own(const {});

  /// Whether a refresh is running; the refresh action is disabled meanwhile.
  late final Signal<bool> refreshing = own(false);

  /// Whether a file drag is hovering over the networks page drop zone.
  late final Signal<bool> draggingConfig = own(false);

  /// Whether the backend answered at least once: the cards stay unknown until
  /// the first successful collection.
  ReadonlySignal<bool> get loaded => running.instancesLoaded;

  /// Why the last refresh failed, or null.
  late final Signal<String?> refreshError = own(null);

  /// The network the detail pane shows, or null when none is selected.
  late final Signal<String?> selectedId = own(null);

  /// The tab the detail pane's instance page shows.
  late final Signal<InstanceTab> instanceTab = own(InstanceTab.peers);

  /// The running network id currently shown in edit mode in the wide detail
  /// pane, or null when showing the instance page.
  late final Signal<String?> editingRunningId = own(null);

  /// Whether the selected network is running, which is what the detail pane
  /// decides between the instance page and the editor.
  late final ReadonlySignal<bool> selectionRunning = derive(
    () => _instanceSummaries.value.containsKey(selectedId.value),
  )..peek();

  /// The rows of the list, in display order.
  late final ReadonlySignal<List<NetworkCardData>> cards = derive(() {
    final settled = loaded.value && refreshError.value == null;
    return [
      for (final MapEntry(:key, value: network) in saved.networks.value.entries)
        _card(key, network, settled: settled),
    ];
  });

  /// The ids the list can select, in display order.
  late final Signal<List<String>> _selectableIds = own(const []);
  ReadonlySignal<List<String>> get selectableIds => _selectableIds;

  /// The gallery-style selection the list runs, entered from the app bar.
  late final MultiSelection selection = MultiSelection(
    selectable: selectableIds,
  );

  /// Whether there is a network to select, so the app bar offers selection.
  late final _canSelect = derive(() => cards.value.isNotEmpty);
  bool get canSelect => _canSelect.value;

  static String tunPermissionReason(AppLocalizations strings, String name) =>
      Platform.isWindows
      ? strings.networkTunWindows(name)
      : strings.networkTunRoot(name);

  bool _disposed = false;
  bool _active = false;
  EffectCleanup? _statusEffect;

  /// The backend to act on: the injected one, else the app's active one.
  NetworkBackend get activeBackend => _backend ?? backends.backend.value;

  /// Whether this platform and build can run the background service.
  bool get serviceSupported => backends.serviceControl.supported;

  /// Whether this controller has been disposed.
  bool get isDisposed => _disposed;

  /// Whether the list is visible in the foreground.
  bool get active => _active;

  /// Whether [id] is being deleted, started, or stopped.
  bool isBusy(String id) {
    final transition = transitions.value[id];
    return deleting.value.contains(id) ||
        transition == NetworkTransition.starting ||
        transition == NetworkTransition.stopping;
  }

  /// Asks before discarding invalid input, when the page supplied a dialog.
  Future<bool> confirmDiscard() => confirmDiscardDialog();

  /// Asks before discarding unapplied changes, when the page supplied a dialog.
  Future<bool> confirmDiscardPending() => confirmDiscardPendingDialog();

  void dispose() {
    _disposed = true;
    _active = false;
    _statusEffect?.call();
    _statusEffect = null;
    selection.dispose();
    // [instances] and [loaded] live in the shared store, which outlives this
    // controller; everything else was created here.
    disposeSignals();
  }
}
