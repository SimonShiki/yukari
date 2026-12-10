import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import 'package:yukari_core/bindings/easytier_ffi_native.dart' show parseConfig;
import 'package:yukari_core/models/models.dart';

import '../../share/share_document.dart';
import '../../share/share_routes.dart';
import '../share_selection.dart';
import '../../signals/instance_logs.dart';
import '../../signals/instances.dart';
import '../../signals/locale.dart';
import '../../signals/networks.dart' as saved;
import 'package:yukari_core/utils/easytier_config_parser.dart';

import 'package:yukari_core/utils/easytier_config_serializer.dart';

import '../../utils/file_read.dart';
import '../../utils/file_save.dart';
import '../../utils/optimistic_store.dart';
import '../../utils/validator.dart';
import 'network_instance_controller.dart';
import 'network_page_controller.dart';
import 'network_tun_access.dart';

export 'network_creator_controller.dart';

part 'network_page_delete.dart';
part 'network_page_export.dart';
part 'network_page_import.dart';

/// The actions the networks list and its detail pane invoke.
///
/// An extension, so the controller's state stays one job per file and the
/// actions only reach it through the controller's own API.
extension NetworkPageActions on NetworkPageController {
  /// Opens the create-network page.
  void createManually() => navigate('/networks/create', null);

  /// Opens the page that streams the saved network [id] as QR frames.
  void shareByQr(String id) => _push(shareSendPath(ShareKind.network, id));

  /// Opens the page that scans a share in from another device.
  void receiveByQr() => _push(shareReceivePath);

  /// The route that shares every selected network as one bundle, or null after
  /// reporting what cannot be shared.
  String? selectionShareRoute() => shareSelection(
    kind: ShareKind.network,
    selection: selection,
    showMessage: showMessage,
  );

  /// Opens the sender on every selected network, above the shell.
  void openSelectionShare() {
    final route = selectionShareRoute();
    if (route != null) _push(route);
  }

  /// Pushes the absolute [route] above the shell, so back returns here.
  void _push(String route) {
    final push = pushRoute;
    if (push != null) {
      push(route);
    } else {
      navigate(route, null);
    }
  }

  /// Opens the instance page while [id] runs, else its editor: what the wide
  /// layout's detail pane shows, reached by route on narrow windows.
  void openDetail(String id) => navigate(
    instances.value.containsKey(id) ? 'network-instance' : 'network-edit',
    id,
  );

  Future<bool> _canLeaveEditor() async {
    if (invalidInput() && !await confirmDiscard()) return false;
    if (pendingChanges() && !await confirmDiscardPending()) return false;
    return !isDisposed;
  }

  /// Opens the editor of [id], unless it is in the middle of a transition or
  /// deletion.
  ///
  /// On wide windows the detail pane switches to the editor in place; narrow
  /// windows navigate to the route.
  Future<void> edit(String id) async {
    if (isBusy(id)) return;
    if (_paneIsOpen) {
      if (!await select(id) || isDisposed) return;
      editingRunningId.value = instances.value.containsKey(id) ? id : null;
      return;
    }
    navigate('network-edit', id);
  }

  /// Closes the wide detail pane's running-network editor back to its instance
  /// view, asking first when leaving would discard invalid or unapplied edits.
  Future<bool> closeRunningEditor() async {
    if (editingRunningId.peek() == null) return true;
    if (!await _canLeaveEditor()) return false;
    editingRunningId.value = null;
    return true;
  }

  /// Opens the log view of [id], which only exists while it runs.
  ///
  /// On wide windows the detail pane is the instance page, so it selects the
  /// network and switches the pane to its logs tab; narrow windows navigate.
  Future<void> log(String id) async {
    if (!instances.value.containsKey(id)) return;
    if (_paneIsOpen) {
      // The selection dialog can outlive the page; a disposed controller
      // writes nothing.
      final settled =
          selectedId.peek() == id && editingRunningId.peek() == id
          ? await closeRunningEditor()
          : await select(id);
      if (settled && !isDisposed) {
        instanceTab.value = InstanceTab.logs;
      }
      return;
    }
    navigate('network-logs', id);
  }

  /// Selects [id], asking first when the editor being left holds invalid or
  /// unapplied input. Exactly one prompt per selection change.
  ///
  /// The wide detail pane always shows a network, so clearing the selection is
  /// a no-op there: a rebuilt list that re-emits "nothing selected" must not
  /// drop the pane or prompt to discard.
  Future<bool> select(String? id) async {
    if (id == null && _paneIsOpen) return true;
    if (id == selectedId.value) return true;
    if (!await _canLeaveEditor()) return false;
    // The dialog can outlive the page, so the answer is only applied while
    // there is still a selection signal to hold it.
    if (isDisposed) return false;
    editingRunningId.value = null;
    selectedId.value = id;
    return true;
  }

  /// Whether the list is beside its detail pane.
  bool get _paneIsOpen => isWide();

  /// Moves the network at [oldIndex] to [newIndex].
  Future<void> reorder(int oldIndex, int newIndex) async {
    try {
      await saved.reorderNetworks(oldIndex, newIndex);
    } catch (_) {
      showMessage(l10n.value.controllerReorderFailed);
    }
  }

  /// Starts [id] when [start], else stops it.
  ///
  /// A `failed` marker does not block a retry: the request is over, and the
  /// card keeps its toggle enabled so the user can try again.
  Future<void> toggle(String id, bool start) async {
    if (isDisposed || !await saved.flushNetworkEdits(id)) return;
    final network = saved.networks.peek()[id];
    if (network == null ||
        isDisposed ||
        isBusy(id) ||
        !loaded.value ||
        refreshError.value != null ||
        instances.value.containsKey(id) == start) {
      return;
    }
    start ? await _start(id, network) : await _stop(id, network);
  }

  /// Sets whether a config file drag is hovering over the page.
  void setDraggingConfig(bool dragging) {
    if (isDisposed || draggingConfig.peek() == dragging) return;
    draggingConfig.value = dragging;
  }

  Future<void> _start(String id, Network network) async {
    if (!await ensureTunAccess(
      activeBackend,
      network,
      onElevationRequired: showTunPermissionWarning,
    )) {
      return;
    }
    if (isDisposed) return;
    transitions.value = {...transitions.value, id: NetworkTransition.starting};
    clearInstanceLogs(id);
    try {
      await activeBackend.start(id, network);
    } catch (error) {
      if (!isDisposed) {
        transitions.value = {
          ...transitions.value,
          id: NetworkTransition.failed,
        };
        showMessage(
          l10n.value.controllerNetworkRun(network.networkName, '$error'),
        );
      }
    }
    await _refreshWhenActive();
  }

  Future<void> _stop(String id, Network network) async {
    if (!isDisposed && editingRunningId.peek() == id) {
      editingRunningId.value = null;
    }
    transitions.value = {...transitions.value, id: NetworkTransition.stopping};
    try {
      await activeBackend.stop([id]);
      // The store outlives this controller, so a settled stop is reflected
      // even if the page is gone.
      forgetInstances([id]);
    } catch (error) {
      if (!isDisposed) {
        transitions.value = {...transitions.value}..remove(id);
        showMessage(
          l10n.value.controllerNetworkStop(network.networkName, '$error'),
        );
      }
    }
    await _refreshWhenActive();
  }

  Future<void> _refreshWhenActive() async {
    if (active && !isDisposed) await refresh();
  }
}

/// A picked config that EasyTier or the editor's rules reject.
class _InvalidConfig implements Exception {
  _InvalidConfig(this.message);

  final String message;
}
