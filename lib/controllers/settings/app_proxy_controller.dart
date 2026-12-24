import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:signals/signals.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/models.dart';

import '../../backend/android_apps.dart';
import '../../models/installed_app.dart';
import '../../signals/app_proxy.dart' as app_proxy;
import '../../signals/backend.dart' as backend_signals;
import '../../signals/instances.dart' as running;
import '../../signals/locale.dart';
import '../signal_scope.dart';

/// State and actions for the Android per-app proxy picker page.
class AppProxyController with SignalScope {
  AppProxyController({
    InstalledAppsSource? appsSource,
    ReadonlySignal<NetworkBackend>? backend,
    ReadonlySignal<Map<String, Instance>>? runningInstances,
    this.showMessage,
  }) : _appsSource = appsSource ?? AndroidInstalledApps(),
       _backend = backend ?? backend_signals.backend,
       _runningInstances = runningInstances ?? running.instances;

  final InstalledAppsSource _appsSource;
  final ReadonlySignal<NetworkBackend> _backend;
  final ReadonlySignal<Map<String, Instance>> _runningInstances;
  final void Function(String message)? showMessage;

  final TextEditingController searchController = TextEditingController();
  bool _disposed = false;

  late final Signal<List<InstalledApp>> apps = own(const []);
  late final Signal<bool> loading = own(false);
  late final Signal<bool> loadError = own(false);
  late final Signal<String> query = own('');
  late final Computed<bool> hasQuery = derive(() => query.value.isNotEmpty)
    ..peek();
  late final Signal<bool> showSystemApps = own(false);
  late final Signal<AppSortBy> sortBy = own(AppSortBy.name);
  late final Signal<bool> ascending = own(true);

  late final Computed<AppProxyMode> mode = derive(
    () => app_proxy.appProxyConfig.value.mode,
  );

  late final Computed<Set<String>> selectedPackages = derive(
    () => app_proxy.appProxyConfig.value.activePackages.toSet(),
  );

  late final Computed<bool> showRestartBar = derive(
    () =>
        app_proxy.appProxyHasPendingChanges.value &&
        _backend.value.kind == BackendKind.ffi &&
        _runningInstances.value.isNotEmpty,
  );

  ReadonlySignal<bool> get applying => app_proxy.appProxyApplying;

  late final Computed<List<InstalledApp>> filteredApps = derive(() {
    final includeSystem = showSystemApps.value;
    final needle = query.value.trim().toLowerCase();
    final criteria = sortBy.value;
    final asc = ascending.value;

    final list = [
      for (final app in apps.value)
        if ((includeSystem || !app.isSystem) &&
            (needle.isEmpty ||
                app.name.toLowerCase().contains(needle) ||
                app.packageName.toLowerCase().contains(needle)))
          app,
    ];

    list.sort((a, b) {
      final cmp = switch (criteria) {
        AppSortBy.name => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        AppSortBy.packageName => a.packageName.toLowerCase().compareTo(
          b.packageName.toLowerCase(),
        ),
        AppSortBy.installDate => a.installedAt.compareTo(b.installedAt),
        AppSortBy.updateDate => a.updatedAt.compareTo(b.updatedAt),
      };
      final ordered = asc ? cmp : -cmp;
      return ordered != 0 ? ordered : a.packageName.compareTo(b.packageName);
    });
    return list;
  });

  Future<void> load() async {
    if (_disposed || loading.peek()) return;
    loading.value = true;
    loadError.value = false;
    try {
      final result = await _appsSource.listApps();
      if (_disposed) return;
      apps.value = result;
    } catch (_) {
      if (_disposed) return;
      loadError.value = true;
    } finally {
      if (!_disposed) loading.value = false;
    }
  }

  void setQuery(String value) => query.value = value;

  void clearQuery() {
    searchController.clear();
    query.value = '';
  }

  void setShowSystemApps(bool value) => showSystemApps.value = value;

  void setSortBy(AppSortBy value) => sortBy.value = value;

  void setAscending(bool value) => ascending.value = value;

  Future<void> toggleApp(String packageName) async {
    final current = app_proxy.appProxyConfig.peek();
    final next = current.togglePackage(packageName);
    if (next == current) return;
    try {
      await app_proxy.updateAppProxy(
        next,
        activeBackend: _backend.peek(),
        hasRunningNetworks: _runningInstances.peek().isNotEmpty,
      );
    } catch (error) {
      if (!_disposed) {
        showMessage?.call(l10n.value.appProxyApplyFailed('$error'));
      }
    }
  }

  Uint8List? cachedIcon(String packageName) =>
      _appsSource.cachedIcon(packageName);

  Future<Uint8List?> loadIcon(String packageName) =>
      _appsSource.loadIcon(packageName);

  void discard() => app_proxy.discardAppProxyChanges();

  Future<void> saveAndRestart() async {
    try {
      await app_proxy.saveAndRestartAppProxy(_backend.peek());
    } catch (error) {
      if (!_disposed) {
        showMessage?.call(l10n.value.appProxyApplyFailed('$error'));
      }
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    searchController.dispose();
    disposeSignals();
  }
}
