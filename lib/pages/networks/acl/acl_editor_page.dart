import 'package:m3e_core/m3e_core.dart' hide M3EMenuAnchor;
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/models.dart';

import '../../../controllers/networks/acl_editor_controller.dart';
import '../../../controllers/networks/acl_stats_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/context_menu/m3e_menu_anchor.dart';
import '../../../widgets/dialog/confirm_dialog.dart';
import '../../../widgets/foreground_active.dart';
import '../../../widgets/snackbar/app_snackbar.dart';
import 'acl_chain_dialog.dart';
import 'acl_chains_tab.dart';
import 'acl_group_dialog.dart';
import 'acl_groups_tab.dart';
import 'acl_import_dialog.dart';
import 'acl_template_dialog.dart';

/// Full EasyTier 2.7 ACL editor page with Chains and Groups tabs.
class AclEditorPage extends StatefulWidget {
  const AclEditorPage({
    super.key,
    required this.networkName,
    this.networkId,
    this.backend,
    this.runningInstances,
    this.statsController,
    this.initialAcl,
    this.onChanged,
    this.controller,
  });

  final String networkName;
  final String? networkId;
  final NetworkBackend? backend;
  final ReadonlySignal<Map<String, Instance>>? runningInstances;
  final AclStatsController? statsController;
  final AclConfig? initialAcl;
  final ValueChanged<AclConfig?>? onChanged;
  final AclEditorController? controller;

  @override
  State<AclEditorPage> createState() => _AclEditorPageState();
}

class _AclEditorPageState extends State<AclEditorPage>
    with
        SingleTickerProviderStateMixin,
        WidgetsBindingObserver,
        ForegroundActive<AclEditorPage> {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  late final AclEditorController _controller =
      widget.controller ??
      AclEditorController(
        initial: widget.initialAcl,
        onChanged: widget.onChanged,
        showMessage: (message) {
          if (mounted) showAppSnackBar(context, message);
        },
      );
  late final AclStatsController? _statsController =
      widget.statsController ??
      (widget.networkId == null
          ? null
          : AclStatsController(
              id: widget.networkId!,
              backend: widget.backend,
              runningInstances: widget.runningInstances,
            ));
  final _menuButtonKey = GlobalKey();
  late final Signal<int> _tabIndex = signal(0);

  @override
  void initState() {
    super.initState();
    if (_statsController != null) startForegroundTracking();
    _tabs.addListener(_onTabChanged);
  }

  @override
  void setActive(bool active) => _statsController?.setActive(active);

  void _onTabChanged() {
    if (_tabIndex.peek() != _tabs.index) _tabIndex.value = _tabs.index;
  }

  @override
  void dispose() {
    if (_statsController != null) stopForegroundTracking();
    _tabs.removeListener(_onTabChanged);
    _tabs.dispose();
    _tabIndex.dispose();
    if (widget.statsController == null) _statsController?.dispose();
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  Future<void> _addChain() async {
    final created = await showAclChainDialog(context);
    if (created != null) _controller.addChain(created);
  }

  Future<void> _addGroup() async {
    final created = await showAclGroupDialog(
      context,
      existingNames: _controller.declaredGroupNames.peek(),
      onGenerateSecret: _controller.generateGroupSecret,
    );
    if (created != null) _controller.addGroup(created);
  }

  Future<void> _pickTemplate() async {
    final kind = await showAclTemplateDialog(context);
    if (kind == null || !mounted) return;
    if (_controller.hasAcl.peek()) {
      final l10n = context.l10n;
      final confirmed = await showConfirmDialog(
        context,
        icon: Icons.auto_awesome_outlined,
        title: l10n.aclTemplateReplaceTitle,
        message: l10n.aclTemplateReplaceDescription,
        confirmLabel: l10n.aclTemplateReplaceConfirm,
      );
      if (!confirmed || !mounted) return;
    }
    _controller.applyTemplate(kind);
    _tabs.animateTo(0);
  }

  Future<void> _importAcl() async {
    final raw = await showAclImportDialog(context);
    if (raw == null || !mounted) return;
    final error = _controller.importFromText(raw);
    if (error != null) _controller.showMessage?.call(error);
  }

  Future<void> _clearAcl() async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      icon: Icons.delete_outline_rounded,
      title: l10n.aclClearTitle,
      message: l10n.aclClearDescription,
      confirmLabel: l10n.aclClearConfirm,
      destructive: true,
    );
    if (confirmed) _controller.clearAcl();
  }

  void _openMenu(M3EMenuAnchorController menu) {
    if (menu.isOpen) return menu.close();
    final box = _menuButtonKey.currentContext!.findRenderObject() as RenderBox;
    menu.openAt(box.localToGlobal(Offset.zero) & box.size);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final title = widget.networkName.trim().isEmpty
        ? l10n.aclEditorTitle
        : l10n.aclEditorTitleNamed(widget.networkName.trim());

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          SignalBuilder(
            builder: (context) {
              final hasAcl = _controller.hasAcl.value;
              return M3EMenuAnchor(
                groups: [
                  [
                    M3EMenuAction(
                      icon: Icons.auto_awesome_outlined,
                      label: l10n.aclMenuFromTemplate,
                      onPressed: _pickTemplate,
                    ),
                    M3EMenuAction(
                      icon: Icons.download_rounded,
                      label: l10n.aclMenuImport,
                      onPressed: _importAcl,
                    ),
                  ],
                  [
                    M3EMenuAction(
                      icon: Icons.upload_file_rounded,
                      label: l10n.aclMenuExportToml,
                      onPressed: hasAcl
                          ? () => _controller.exportToml(widget.networkName)
                          : null,
                    ),
                    M3EMenuAction(
                      icon: Icons.data_object_rounded,
                      label: l10n.aclMenuExportJson,
                      onPressed: hasAcl
                          ? () => _controller.exportJson(widget.networkName)
                          : null,
                    ),
                  ],
                  if (hasAcl)
                    [
                      M3EMenuAction(
                        icon: Icons.delete_outline_rounded,
                        label: l10n.aclMenuClear,
                        destructive: true,
                        onPressed: _clearAcl,
                      ),
                    ],
                ],
                childBuilder: (context, menu) => IconButton(
                  key: _menuButtonKey,
                  tooltip: l10n.cardMoreOptions(title),
                  onPressed: () => _openMenu(menu),
                  icon: const Icon(Icons.more_vert_rounded),
                ),
              );
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: l10n.aclTabChains),
            Tab(text: l10n.aclTabGroups),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          AclChainsTab(
            controller: _controller,
            onPickTemplate: _pickTemplate,
            onAddChain: _addChain,
            ruleStats: _statsController?.ruleStats,
          ),
          AclGroupsTab(controller: _controller),
        ],
      ),
      floatingActionButton: SignalBuilder(
        builder: (context) => _tabIndex.value == 0
            ? M3EFab(
                tooltip: l10n.aclAddChain,
                onPressed: _addChain,
                icon: const Icon(Icons.add),
              )
            : M3EFab(
                tooltip: l10n.aclAddGroup,
                onPressed: _addGroup,
                icon: const Icon(Icons.group_add_outlined),
              ),
      ),
    );
  }
}
