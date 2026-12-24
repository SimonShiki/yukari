import 'dart:io';

import 'package:signals/signals.dart';

import '../backend/android_backend.dart';

import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/backend/ffi_backend.dart';
import 'package:yukari_core/backend/ipc/ipc_endpoint.dart';

import 'package:yukari_core/backend/service_backend.dart';

import '../backend/system/module_service_control.dart';
import '../backend/system/service_control.dart';

import 'package:yukari_core/models/models.dart';

import 'app_proxy.dart';
import 'instances.dart' as running;
import 'settings.dart';

/// Private backing signal for the active backend.
/// Use [backend] for readonly access and [switchBackend] for changes.
final Signal<NetworkBackend> _backend = signal(FfiBackend());

/// The backend that runs network instances: in process, or in the service.
///
/// [initBackend] restores the user's choice once at app startup, after
/// [initSettings]. [switchBackend] changes it, and the choice persists across
/// launches. Read `backend.value` at the moment you act on it rather than
/// holding on to it, as it changes when the user switches.
ReadonlySignal<NetworkBackend> get backend => _backend;

/// The active backend's kind, for every page that reads it.
final Computed<BackendKind> backendKind = computed(() => _backend.value.kind);

/// The active backend's connection status, for every page that reads it.
final Computed<BackendStatus> backendStatus = computed(
  () => _backend.value.status.value,
);

/// Asks Settings to scroll the background service section into view on arrival.
final Signal<bool> focusServiceSection = signal(false);

/// Controls the background service, which [BackendKind.service] talks to.
late final ServiceControl serviceControl;

/// Restores the backend the user chose, for the app data directory [dataDir].
Future<void> initBackend(String dataDir) async {
  serviceControl = Platform.isAndroid
      ? ModuleServiceControl(dataDir: dataDir)
      : SystemServiceControl(dataDir: dataDir);
  final preferred = settings.workingMode.backend.value;
  final next = _create(_available(preferred));
  _backend.value = next;
  running.bindInstanceChanges(next);
}

/// Switches to the [kind] backend. Instances of an in-process backend stop.
Future<void> switchBackend(BackendKind kind) async {
  if (_backend.peek().kind == kind) return;
  final previous = _backend.peek();
  final next = _create(kind);
  _backend.value = next;
  running.bindInstanceChanges(next);
  settings.workingMode.setBackend(kind);
  await previous.dispose();
}

/// [kind], or the in-process backend when the service cannot run here.
BackendKind _available(BackendKind kind) =>
    kind == BackendKind.service && serviceControl.supported
    ? kind
    : BackendKind.ffi;

NetworkBackend _create(BackendKind kind) => switch (kind) {
  BackendKind.service => ServiceBackend(
    () => IpcEndpoint.locate(serviceControl.dataDir),
  ),
  BackendKind.ffi =>
    Platform.isAndroid
        ? AndroidBackend(
            onRevoked: running.forgetInstances,
            appProxy: () => savedAppProxyConfig.peek(),
          )
        : FfiBackend(),
};
