import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../controllers/settings/backend_settings_controller.dart';
import '../../l10n/l10n.dart';
import '../../signals/backend.dart' as backend_signals;
import '../../widgets/form_section/section_list.dart';
import '../../widgets/snackbar/app_snackbar.dart';
import 'widgets/app_proxy_restart_bar.dart';
import 'widgets/backend_mode_section.dart';
import 'widgets/behavior_section.dart';
import 'widgets/interface_section.dart';
import 'widgets/networks_section.dart';
import 'widgets/service_section.dart';
import 'widgets/switch_backend_dialog.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, this.controller});

  final BackendSettingsController? controller;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final GlobalKey _serviceSectionKey = GlobalKey();
  late final BackendSettingsController _controller =
      widget.controller ?? _createController();
  late final EffectCleanup _focusServiceEffect;

  BackendSettingsController _createController() => BackendSettingsController(
    showMessage: (message) => showAppSnackBar(context, message),
    confirmStopNetworks: (kind, count) =>
        confirmSwitchBackend(context, kind, count),
  );

  @override
  void initState() {
    super.initState();
    var initializing = true;
    _focusServiceEffect = effect(() {
      if (!backend_signals.focusServiceSection.value) return;
      if (!initializing) unawaited(_controller.refresh());
      WidgetsBinding.instance
        ..addPostFrameCallback((_) {
          backend_signals.focusServiceSection.value = false;
          _scrollToService();
        })
        ..ensureVisualUpdate();
    });
    initializing = false;
    unawaited(_controller.refresh());
  }

  void _scrollToService() {
    if (!mounted) return;
    final target = _serviceSectionKey.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: Durations.medium2,
      curve: Easing.emphasizedDecelerate,
      alignment: 0.1,
    );
  }

  @override
  void dispose() {
    _focusServiceEffect();
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.l10n.navSettings)),
      body: SafeArea(
        child: SectionList(
          children: [
            BackendModeSection(controller: _controller),
            ServiceSection(key: _serviceSectionKey, controller: _controller),
            NetworksSection(controller: _controller),
            InterfaceSection(controller: _controller),
            BehaviorSection(controller: _controller),
            SignalBuilder(
              builder: (context) => _controller.showAppProxyRestartBar
                  ? const SizedBox(height: 80)
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: AppProxyRestartBar(
        visible: () => _controller.showAppProxyRestartBar,
        applying: () => _controller.appProxyApplying.value,
        onDiscard: _controller.discardAppProxyChanges,
        onSaveAndRestart: _controller.saveAndRestartAppProxy,
      ),
    );
}
