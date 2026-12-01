part of 'backend_settings_controller.dart';

extension AppProxySettingsActions on BackendSettingsController {
  /// Whether Android per-app proxy settings should be shown.
  bool get appProxySupported => _appProxySupported ?? Platform.isAndroid;

  /// Current per-app proxy mode (draft if pending, else saved).
  AppProxyMode get appProxyMode => app_proxy.appProxyConfig.value.mode;

  /// Number of selected packages in the active mode.
  int get appProxySelectedCount =>
      app_proxy.appProxyConfig.value.activePackages.length;

  /// Whether the restart notice toolbar should be shown on the settings page.
  bool get showAppProxyRestartBar =>
      appProxySupported &&
      app_proxy.appProxyHasPendingChanges.value &&
      kind.value == BackendKind.ffi &&
      _runningInstances.value.isNotEmpty;

  /// Whether saving and restarting the VPN is currently in progress.
  ReadonlySignal<bool> get appProxyApplying => app_proxy.appProxyApplying;

  Future<void> selectAppProxyMode(AppProxyMode mode) async {
    final current = app_proxy.appProxyConfig.peek();
    if (current.mode == mode) return;
    try {
      await app_proxy.updateAppProxy(
        current.copyWith(mode: mode),
        activeBackend: _backend.peek(),
        hasRunningNetworks: _runningInstances.peek().isNotEmpty,
      );
    } catch (error) {
      if (!_disposed) {
        showMessage(l10n.value.appProxyApplyFailed('$error'));
      }
    }
  }

  void discardAppProxyChanges() => app_proxy.discardAppProxyChanges();

  Future<void> saveAndRestartAppProxy() async {
    try {
      await app_proxy.saveAndRestartAppProxy(_backend.peek());
    } catch (error) {
      if (!_disposed) {
        showMessage(l10n.value.appProxyApplyFailed('$error'));
      }
    }
  }
}
