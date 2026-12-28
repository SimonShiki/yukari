import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../controllers/multi_selection.dart';
import '../../controllers/networks/network_page_controller.dart';
import '../../l10n/l10n.dart';
import '../../models/network_card_data.dart';
import '../../utils/design_tokens.dart';
import 'widgets/network_card/network_card_geometry.dart';
import '../../widgets/navigation/app_shell_scope.dart';
import '../../widgets/selection/selection_chrome.dart';
import '../../widgets/selection/selection_fab_menu.dart';
import '../../widgets/selection/selection_switch.dart';
import '../../widgets/snackbar/app_snackbar.dart';
import 'editor_exit_guard.dart';
import '../../widgets/foreground_active.dart';
import 'network_create_menu.dart';
import 'network_editor_page.dart';
import 'network_instance_page.dart';
import 'network_page_dialogs.dart';
import 'widgets/network_drop_zone.dart';
import 'widgets/networks_list_pane.dart';

/// The networks list, with the selected network beside it on wide windows.
class NetworksPage extends StatefulWidget {
  const NetworksPage({super.key, this.controller});

  final NetworkPageController? controller;

  @override
  State<NetworksPage> createState() => _NetworksPageState();
}

class _NetworksPageState extends State<NetworksPage>
    with WidgetsBindingObserver, ForegroundActive<NetworksPage> {
  late final NetworkPageController _controller =
      widget.controller ??
      NetworkPageController(
        navigate: _navigate,
        pushRoute: (route) => context.push(route),
        showMessage: showSnackBar,
        confirmDelete: (networks) => confirmDeleteNetworks(context, networks),
        showTunPermissionWarning: (network) => showTunPermissionWarningDialog(
          context,
          network,
          _controller.activeBackend,
          serviceSupported: _controller.serviceSupported,
        ),
        isWide: () => _wide,
        invalidInput: _paneInvalid,
        confirmDiscardDialog: () => confirmDiscardChanges(context),
        pendingChanges: _panePending,
        confirmDiscardPendingDialog: () =>
            confirmDiscardPendingChanges(context),
      );

  /// The window class the last layout ran with, for the controller's actions.
  bool _wide = false;

  Key get _paneGuardKey => paneGuardKey(_controller.selectedId.value ?? '');

  bool _paneInvalid() => hasInvalidInput(_paneGuardKey);

  bool _panePending() => hasPendingChanges(_paneGuardKey);

  void _discardPane() => discardExitGuard(_paneGuardKey);

  @override
  void initState() {
    super.initState();
    startForegroundTracking();
    _controller.start();
    registerExitGuard(
      networksGuardKey,
      _paneInvalid,
      hasPendingChanges: _panePending,
      onDiscard: _discardPane,
    );
  }

  /// The 10s refresh only runs while the list is visible in the foreground.
  @override
  void setActive(bool active) => _controller.setActive(active);

  @override
  void dispose() {
    stopForegroundTracking();
    unregisterExitGuard(networksGuardKey);
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  void _navigate(String route, String? id) {
    if (id == null || route.startsWith('/')) {
      context.go(route);
    } else {
      context.goNamed(
        route,
        pathParameters: {'id': id},
        extra: takeNetworkCardOrigin(),
      );
    }
  }

  Future<void> _select(
    List<NetworkCardData> cards,
    int? index, {
    required bool wide,
    required bool fromCard,
  }) async {
    final id = index == null || index >= cards.length ? null : cards[index].id;
    // The wide pane always shows a network, so a deselect keeps the selection.
    if (id == null && wide) return;
    if (id != null && !await _controller.select(id)) return;
    if (!mounted || index == null || id == null || wide) return;
    // Narrow windows have no detail pane, so every tap opens the route once.
    if (fromCard) {
      withNetworkCardOrigin(cards[index], () => _controller.openDetail(id));
    } else {
      _controller.openDetail(id);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= AppLayout.widePaneBreakpoint;
      _wide = wide;
      return wide
          ? _wideScaffold(context, constraints.maxWidth)
          : _narrowScaffold(context);
    },
  );

  /// Compact single-pane layout: one scaffold, bars swap in place on select.
  Widget _narrowScaffold(BuildContext context) {
    final selection = _controller.selection;
    return SelectionScope(
      selection: selection,
      child: Scaffold(
        appBar: SelectionAppBarSwitch(
          selection: selection,
          bar: _appBar(context),
        ),
        floatingActionButton: ShellFabTransition(
          child: SelectionFabSwitch(
            selection: selection,
            selecting: _selectionFab(selection),
            menu: NetworkCreateMenu(controller: _controller),
          ),
        ),
        body: NetworkDropZone(
          controller: _controller,
          child: SafeArea(
            child: NetworksListPane(
              controller: _controller,
              wide: false,
              onSelect: (cards, index, {fromCard = false}) =>
                  _select(cards, index, wide: false, fromCard: fromCard),
            ),
          ),
        ),
      ),
    );
  }

  /// Wide list-detail layout: both panes sit on matching rounded `surface`
  /// cards over the `surfaceContainer` backdrop shared with the rail, so
  /// unselected list cards keep crisp contrast against their pane background.
  Widget _wideScaffold(BuildContext context, double availableWidth) {
    final selection = _controller.selection;
    final colors = Theme.of(context).colorScheme;
    final hinge = verticalHingeBoundsOf(context);
    final listWidth = availableWidth < 960
        ? AppLayout.compactListPaneWidth
        : AppLayout.listPaneWidth;
    final listPane = Padding(
      padding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
      child: Material(
        color: colors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(AppRadii.segmentOuter),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Scaffold(
          backgroundColor: colors.surface,
          appBar: SelectionAppBarSwitch(
            selection: selection,
            bar: _appBar(context, surfaceColor: colors.surface),
          ),
          floatingActionButton: SelectionFabSwitch(
            selection: selection,
            selecting: _selectionFab(selection),
            menu: NetworkCreateMenu(controller: _controller),
          ),
          body: NetworksListPane(
            controller: _controller,
            wide: true,
            onSelect: (cards, index, {fromCard = false}) =>
                _select(cards, index, wide: true, fromCard: fromCard),
          ),
        ),
      ),
    );
    return SelectionScope(
      selection: selection,
      child: Scaffold(
        backgroundColor: colors.surfaceContainer,
        body: NetworkDropZone(
          controller: _controller,
          child: SafeArea(
            child: SignalBuilder(
              builder: (context) {
                final id = _controller.selectedId.value;
                if (id == null) return listPane;
                final running = _controller.selectionRunning.value;
                final showEditor =
                    !running || _controller.editingRunningId.value == id;
                final detail = _detailPane(
                  context,
                  id,
                  showEditor: showEditor,
                  onCloseEditor: running && showEditor
                      ? () => unawaited(_controller.closeRunningEditor())
                      : null,
                );
                return Row(
                  children: [
                    SizedBox(
                      width: hinge == null ? listWidth : hinge.left,
                      child: listPane,
                    ),
                    if (hinge != null) SizedBox(width: hinge.width),
                    Expanded(child: detail),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  SelectionFabMenu _selectionFab(MultiSelection selection) => SelectionFabMenu(
    selection: selection,
    onShare: _controller.openSelectionShare,
    onDelete: _controller.deleteSelection,
  );

  /// The page's own app bar: the title, and the way into selection while there
  /// is a network to select.
  AppBar _appBar(BuildContext context, {Color? surfaceColor}) => AppBar(
    backgroundColor: surfaceColor,
    title: Text(context.l10n.navNetworks),
    actions: [
      SignalBuilder(
        builder: (context) => _controller.canSelect
            ? SelectionEntry(selection: _controller.selection)
            : const SizedBox.shrink(),
      ),
    ],
  );

  Widget _detailPane(
    BuildContext context,
    String id, {
    required bool showEditor,
    VoidCallback? onCloseEditor,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
    child: Material(
      color: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.segmentOuter)),
      ),
      clipBehavior: Clip.antiAlias,
      child: showEditor
          ? NetworkEditorPage(
              key: ValueKey('editor-$id'),
              id: id,
              guardKey: paneGuardKey(id),
              onClose: onCloseEditor,
            )
          : NetworkInstancePage(
              key: ValueKey('instance-$id'),
              id: id,
              tab: _controller.instanceTab,
              onEdit: () => unawaited(_controller.edit(id)),
            ),
    ),
  );
}
