import 'package:go_router/go_router.dart';
import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../controllers/networks/network_instance_controller.dart';
import '../../l10n/l10n.dart';
import 'widgets/missing_network_state.dart';
import '../../widgets/foreground_active.dart';
import '../../widgets/snackbar/app_snackbar.dart';
import 'acl/acl_stats_page.dart';
import 'widgets/instance_tabs.dart';

export '../../controllers/networks/network_instance_controller.dart'
    show InstanceTab;

/// One network's instance: its peers, and its logs.
class NetworkInstancePage extends StatefulWidget {
  const NetworkInstancePage({
    super.key,
    required this.id,
    this.initialTab,
    this.tab,
    this.controller,
    this.onEdit,
  });

  /// Key of the network in the saved network collection.
  final String id;

  /// The tab the route asks for, or null for the peers tab.
  final InstanceTab? initialTab;

  /// A signal the list page keeps its detail pane's tab in, kept in sync both
  /// ways by the controller this page creates.
  final Signal<InstanceTab>? tab;

  final NetworkInstanceController? controller;

  /// Optional edit callback when embedded in the wide detail pane.
  final VoidCallback? onEdit;

  @override
  State<NetworkInstancePage> createState() => _NetworkInstancePageState();
}

class _NetworkInstancePageState extends State<NetworkInstancePage>
    with
        SingleTickerProviderStateMixin,
        WidgetsBindingObserver,
        ForegroundActive<NetworkInstancePage> {
  late final NetworkInstanceController _controller =
      widget.controller ??
      NetworkInstanceController(
        id: widget.id,
        initialTab: widget.initialTab ?? InstanceTab.peers,
        tab: widget.tab,
        showMessage: showSnackBar,
      );
  late final TabController _tabs = TabController(
    length: 2,
    vsync: this,
    initialIndex: _controller.selectedTab.value.index,
  );
  late final void Function() _stopTabEffect;

  @override
  void initState() {
    super.initState();
    startForegroundTracking();
    _tabs.addListener(_pushTab);
    // Controller -> widget: the controller owns the selected tab, and the
    // listener below reports the user's own switches back to it.
    _stopTabEffect = effect(() {
      final tab = _controller.selectedTab.value;
      if (_tabs.index != tab.index) _tabs.index = tab.index;
    });
  }

  void _pushTab() => _controller.selectTab(InstanceTab.values[_tabs.index]);

  /// The 2s refresh only runs while the page is in the foreground.
  @override
  void setActive(bool active) => _controller.setActive(active);

  @override
  void dispose() {
    stopForegroundTracking();
    _stopTabEffect();
    _tabs.dispose();
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  /// Only whether the network exists decides between the instance and "not
  /// found"; the tabs and the title watch the rest.
  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) => _controller.missing.value
        ? Scaffold(
            appBar: AppBar(title: Text(context.l10n.networkMissing)),
            body: MissingNetworkState(onGoBack: () => context.go('/networks')),
          )
        : _instance(context),
  );

  void _edit() {
    if (widget.onEdit case final onEdit?) {
      onEdit();
      return;
    }
    GoRouter.maybeOf(context)
        ?.pushNamed('network-edit', pathParameters: {'id': widget.id});
  }

  void _openAclStats() {
    final canEdit = widget.onEdit != null || GoRouter.maybeOf(context) != null;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AclStatsPage(
          id: widget.id,
          backend: _controller.activeBackend,
          onEdit: canEdit ? _edit : null,
        ),
      ),
    );
  }

  Widget _instance(BuildContext context) {
    final l10n = context.l10n;
    final canEdit = widget.onEdit != null || GoRouter.maybeOf(context) != null;
    return Scaffold(
      appBar: AppBar(
        title: SignalBuilder(
          builder: (context) => Text(_controller.name.value),
        ),
        actions: [
          SignalBuilder(
            builder: (context) => _controller.showAclStatsAction.value
                ? IconButton(
                    tooltip: l10n.aclStatsAction,
                    onPressed: _openAclStats,
                    icon: const Icon(Icons.shield_outlined),
                  )
                : const SizedBox.shrink(),
          ),
          if (canEdit)
            SignalBuilder(
              builder: (context) =>
                  _controller.selectedTab.value == InstanceTab.logs
                  ? IconButton(
                      tooltip: l10n.commonEdit,
                      onPressed: _edit,
                      icon: const Icon(Icons.edit_rounded),
                    )
                  : const SizedBox.shrink(),
            ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: l10n.networkPeers),
            Tab(text: l10n.networkLogs),
          ],
        ),
      ),
      floatingActionButton: canEdit
          ? SignalBuilder(
              builder: (context) =>
                  _controller.selectedTab.value == InstanceTab.peers
                  ? M3EFab(
                      tooltip: l10n.commonEdit,
                      onPressed: _edit,
                      icon: const Icon(Icons.edit_rounded),
                    )
                  : const SizedBox.shrink(),
            )
          : null,
      body: SafeArea(
        child: TabBarView(
          controller: _tabs,
          children: [
            InstancePeersTab(controller: _controller),
            InstanceLogsTab(controller: _controller),
          ],
        ),
      ),
    );
  }
}
