import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yukari/signals/app_proxy.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/storage/app_proxy_store.dart';

import '../fake_backend.dart';

class _RecordingAppProxyBackend extends FakeBackend {
  _RecordingAppProxyBackend(this._kind);

  final BackendKind _kind;
  final applied = <AppProxyConfig>[];

  @override
  BackendKind get kind => _kind;

  @override
  Future<void> applyAppProxy(AppProxyConfig config) async {
    applied.add(config);
  }
}

void main() {
  test('Service mode applies immediately and never stages a draft', () async {
    final dir = Directory.systemTemp.createTempSync('yukari_app_proxy_sig_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = AppProxyStore.inDirectory(dir.path);
    await initAppProxy(store);

    final backend = _RecordingAppProxyBackend(BackendKind.service);
    final next = AppProxyConfig.normalized(
      mode: AppProxyMode.allow,
      allowPackages: ['com.example.app'],
    );

    await updateAppProxy(
      next,
      activeBackend: backend,
      hasRunningNetworks: true,
    );

    expect(appProxyHasPendingChanges.value, isFalse);
    expect(savedAppProxyConfig.value, next);
    expect(appProxyConfig.value, next);
    expect(backend.applied, [next]);
    expect(await store.load(), next);
  });

  test('App mode with running network stages draft, supports discard and saveAndRestart', () async {
    final dir = Directory.systemTemp.createTempSync('yukari_app_proxy_sig2_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = AppProxyStore.inDirectory(dir.path);
    await initAppProxy(store);

    final backend = _RecordingAppProxyBackend(BackendKind.ffi);
    final next = AppProxyConfig.normalized(
      mode: AppProxyMode.deny,
      denyPackages: ['com.example.bypass'],
    );

    await updateAppProxy(
      next,
      activeBackend: backend,
      hasRunningNetworks: true,
    );

    expect(appProxyHasPendingChanges.value, isTrue);
    expect(appProxyConfig.value, next);
    expect(savedAppProxyConfig.value, const AppProxyConfig());
    expect(backend.applied, isEmpty);

    discardAppProxyChanges();
    expect(appProxyHasPendingChanges.value, isFalse);
    expect(appProxyConfig.value, const AppProxyConfig());

    await updateAppProxy(
      next,
      activeBackend: backend,
      hasRunningNetworks: true,
    );
    await saveAndRestartAppProxy(backend);

    expect(appProxyHasPendingChanges.value, isFalse);
    expect(savedAppProxyConfig.value, next);
    expect(backend.applied, [next]);
    expect(await store.load(), next);
  });
}
