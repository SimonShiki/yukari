import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/models.dart';

import '../../../controllers/networks/acl_editor_controller.dart';
import '../../../controllers/networks/acl_stats_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/dialog/confirm_dialog.dart';
import '../../../widgets/foreground_active.dart';
import '../../../widgets/snackbar/app_snackbar.dart';
import 'acl_chain_dialog.dart';
import 'acl_chains_tab.dart';
import 'acl_editor_menu.dart';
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
  late final AclEditorController _controller =
      widget.controller ??
      AclEditorController(
        initial: widget.initialAcl,
        onChanged: widget.onChanged,
        showMessage: showSnackBar,
      );
  late final TabController _tabs = TabController(
    length: 2,
    vsync: this,
    initialIndex: _controller.tabIndex.peek(),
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
  late final void Function() _stopTabEffect;

  @override
  void initState() {
    super.initState();
    if (_statsController != null) startForegroundTracking();
    _tabs.addListener(_pushTab);
    _stopTabEffect = effect(() {
      final index = _controller.tabIndex.value;
      if (_tabs.index != index) _tabs.animateTo(index);
    });
  }

  @override
  void setActive(bool active) => _statsController?.setActive(active);

  void _pushTab() => _controller.selectTab(_tabs.index);

  @override
  void dispose() {
    if (_statsController != null) stopForegroundTracking();
    _stopTabEffect();
    _tabs.removeListener(_pushTab);
    _tabs.dispose();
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

  Future<bool> _confirmReplaceAcl({
    required IconData icon,
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    if (!_controller.hasAcl.peek()) return mounted;
    final confirmed = await showConfirmDialog(
      context,
      icon: icon,
      title: title,
      message: message,
      confirmLabel: confirmLabel,
    );
    return confirmed && mounted;
  }

  Future<void> _pickTemplate() async {
    final kind = await showAclTemplateDialog(context);
    if (kind == null || !mounted) return;
    final l10n = context.l10n;
    if (!await _confirmReplaceAcl(
      icon: Icons.auto_awesome_outlined,
      title: l10n.aclTemplateReplaceTitle,
      message: l10n.aclTemplateReplaceDescription,
      confirmLabel: l10n.aclTemplateReplaceConfirm,
    )) {
      return;
    }
    _controller.applyTemplate(kind);
    _controller.selectTab(0);
  }

  Future<void> _importAcl() async {
    final parsed = await showAclImportDialog(context);
    if (parsed == null || !mounted) return;
    final l10n = context.l10n;
    if (!await _confirmReplaceAcl(
      icon: Icons.download_rounded,
      title: l10n.aclImportReplaceTitle,
      message: l10n.aclImportReplaceDescription,
      confirmLabel: l10n.aclImportReplaceConfirm,
    )) {
      return;
    }
    _controller.importConfig(parsed);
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
          AclEditorMenu(
            controller: _controller,
            title: title,
            networkName: widget.networkName,
            onPickTemplate: _pickTemplate,
            onImport: _importAcl,
            onClear: _clearAcl,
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
      body: SafeArea(
        child: TabBarView(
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
      ),
      floatingActionButton: SignalBuilder(
        builder: (context) => _controller.tabIndex.value == 0
            ? M3EFab(
                tooltip: l10n.aclAddChain,
                onPressed: _addChain,
                icon: const Icon(Icons.add_rounded),
              )
            : M3EFab(
                tooltip: l10n.aclAddGroup,
                onPressed: _addGroup,
                icon: const Icon(Icons.group_add_rounded),
              ),
      ),
    );
  }
}
