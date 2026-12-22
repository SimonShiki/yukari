import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../controllers/networks/network_editor_controller.dart';
import '../../l10n/l10n.dart';
import '../../signals/backend.dart' as backends;
import '../../widgets/restart_bar/restart_bar.dart';
import 'network_page_dialogs.dart';
import 'widgets/missing_network_state.dart';
import '../../widgets/snackbar/app_snackbar.dart';
import 'editor_exit_guard.dart';
import 'editor_pop_guard.dart';
import 'widgets/advanced_tab.dart';
import 'widgets/editor_basic_tab.dart';

/// The network editor: the Basic and Advanced tabs of one saved network.
///
/// It saves after a pause in accepted edits; only invalid input asks before
/// leaving, through the guard registered for this page.
class NetworkEditorPage extends StatefulWidget {
  const NetworkEditorPage({
    super.key,
    required this.id,
    this.controller,
    this.guardKey,
    this.onClose,
  });

  /// Key of the network in the saved network collection.
  final String id;

  final NetworkEditorController? controller;

  /// The key this page registers its exit guard under. Defaults to the route's
  /// own key; the list page passes its detail pane's key.
  final Key? guardKey;

  /// Optional close callback shown as a back button when embedded in a pane.
  final VoidCallback? onClose;

  @override
  State<NetworkEditorPage> createState() => _NetworkEditorPageState();
}

class _NetworkEditorPageState extends State<NetworkEditorPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final NetworkEditorController _controller =
      widget.controller ??
      NetworkEditorController(
        id: widget.id,
        showMessage: (message) => showAppSnackBar(context, message),
        showTunPermissionWarning: (network) => showTunPermissionWarningDialog(
          context,
          network,
          backends.backend.peek(),
          serviceSupported: backends.serviceControl.supported,
        ),
      );
  late final TabController _tabs = TabController(length: 2, vsync: this);
  int _formRevision = 0;
  GlobalKey<FormState> _basicForm = GlobalKey<FormState>();
  GlobalKey<FormState> _advancedForm = GlobalKey<FormState>();
  late final Key _guardKey = widget.guardKey ?? editorGuardKey(widget.id);

  void _syncFormRevision(int revision) {
    if (_formRevision == revision) return;
    _formRevision = revision;
    _basicForm = GlobalKey<FormState>();
    _advancedForm = GlobalKey<FormState>();
  }

  /// Whether each tab's form is valid, as of the latest re-reading. A tab
  /// nobody opened counts as valid, exactly like [hasInvalidInput].
  final Signal<bool> _basicValid = signal(true);
  final Signal<bool> _advancedValid = signal(true);

  /// The stop function of the effect that re-reads both forms whenever the
  /// working copy changes.
  void Function()? _stopValidityEffect;

  /// Whether a re-reading is already scheduled for the end of this frame.
  bool _revalidateScheduled = false;

  ({bool basic, bool advanced}) _validateForms() => (
    basic: _basicForm.currentState?.validate() ?? true,
    advanced: _advancedForm.currentState?.validate() ?? true,
  );

  /// Both tabs count, and a tab nobody opened has no invalid input to find.
  bool get hasInvalidInput {
    final valid = _validateForms();
    return !(valid.basic && valid.advanced);
  }

  /// Re-reads both forms, deferred to the end of the frame.
  ///
  /// The forms' own validity is the one source the guard and the pop guard
  /// share. It is re-read after a change in either form *and* after a change of
  /// the working copy, because a flag can enable a field that already holds
  /// invalid text without any field value changing. The re-reading is deferred
  /// so `Form.validate()` never runs inside a build, which a controller write
  /// made during one (the working copy's first value, or a field syncing its
  /// controller after a frame) would otherwise cause.
  void _revalidate() {
    if (_revalidateScheduled) return;
    _revalidateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _revalidateScheduled = false;
      if (!mounted) return;
      final valid = _validateForms();
      _basicValid.value = valid.basic;
      _advancedValid.value = valid.advanced;
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    registerExitGuard(
      _guardKey,
      () => hasInvalidInput,
      hasPendingChanges: () => _controller.hasPendingChanges.peek(),
      onDiscard: _controller.discard,
    );
    _stopValidityEffect = effect(() {
      // A flag, a generated key or any other model change can flip a form's
      // validity without touching a field's value.
      _controller.working.value;
      _controller.resetRevision.value;
      _revalidate();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _controller.flush().ignore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.flush().ignore();
    unregisterExitGuard(_guardKey);
    _tabs.dispose();
    _stopValidityEffect?.call();
    _basicValid.dispose();
    _advancedValid.dispose();
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  /// Only whether the network exists decides between the editor and "not
  /// found"; the editor's own parts watch the rest.
  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) => _controller.missing.value
        ? Scaffold(
            appBar: AppBar(title: Text(context.l10n.networkMissing)),
            body: MissingNetworkState(
              onGoBack: () => Navigator.of(context).pop(),
            ),
          )
        : _editor(context),
  );

  Future<void> _applyChanges() async {
    final valid = _validateForms();
    _basicValid.value = valid.basic;
    _advancedValid.value = valid.advanced;
    if (!valid.basic) {
      _tabs.animateTo(0);
      return;
    }
    if (!valid.advanced) {
      _tabs.animateTo(1);
      return;
    }
    await _controller.applyChanges();
  }

  Widget _keepAliveTab(Widget Function(Key key) build) => _KeepAlive(
    child: SignalBuilder(
      builder: (context) {
        final rev = _controller.resetRevision.value;
        _syncFormRevision(rev);
        return build(ValueKey(rev));
      },
    ),
  );

  Widget _editor(BuildContext context) {
    final l10n = context.l10n;
    final page = Scaffold(
      appBar: AppBar(
        leading: widget.onClose != null
            ? BackButton(onPressed: widget.onClose)
            : null,
        title: SignalBuilder(
          builder: (context) =>
              Text(l10n.networkEditNamed(_controller.name.value)),
        ),
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: l10n.networkBasic),
            Tab(text: l10n.networkAdvanced),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _keepAliveTab(
            (key) => EditorBasicTab(
              key: key,
              controller: _controller,
              formKey: _basicForm,
              onChanged: _revalidate,
            ),
          ),
          _keepAliveTab(
            (key) => EditorAdvancedTab(
              key: key,
              controller: _controller,
              formKey: _advancedForm,
              onChanged: _revalidate,
            ),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: SignalBuilder(
        builder: (context) {
          final hot = _controller.canHotApply.value;
          return RestartBar(
            toolbarKey: const ValueKey('network-editor-restart-toolbar'),
            visible: () => _controller.showRestartBar.value,
            applying: () => _controller.applying.value,
            noticeTooltip: hot
                ? l10n.networkApplyNotice
                : l10n.networkRestartNotice,
            label: l10n.networkApplyRequired,
            discardLabel: l10n.networkDiscard,
            applyLabel: hot ? l10n.networkApply : l10n.networkSaveAndRestart,
            onDiscard: _controller.discard,
            onApply: _applyChanges,
          );
        },
      ),
    );
    // Only the page that owns the route guards its pop; the list's pane passes
    // its own guard key and must leave its host route alone.
    if (widget.guardKey != null) return page;
    return EditorPopGuard(
      basicValid: _basicValid,
      advancedValid: _advancedValid,
      hasPendingChanges: _controller.hasPendingChanges,
      applying: _controller.applying,
      guardKey: _guardKey,
      child: page,
    );
  }
}

/// Keeps a tab's fields, their text and their errors alive across switches.
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
