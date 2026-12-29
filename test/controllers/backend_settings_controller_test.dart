import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:signals/signals.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/backend/ffi_backend.dart';
import 'package:yukari_core/backend/service_backend.dart';
import 'package:yukari/backend/system/service_control.dart';
import 'package:yukari/controllers/settings/backend_settings_controller.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari/signals/backend.dart' as backend_signals;
import 'package:yukari/signals/settings.dart';

import '../fake_backend.dart';
import '../fake_service_control.dart';
import '../networks_fixture.dart';

void main() {
  // Switching modes persists the choice.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('reads and writes the interface language through the settings', () {
    final controller = _build(control: FakeServiceControl());
    addTearDown(controller.dispose);

    controller.selectLanguage(const Locale('zh'));

    expect(controller.language.value, const Locale('zh'));
    expect(settings.interface.locale.value, const Locale('zh'));

    controller.selectLanguage(null);
    expect(controller.language.value, isNull);
  });

  test('reads and writes the page transitions through the settings', () {
    final controller = _build(control: FakeServiceControl());
    addTearDown(controller.dispose);
    addTearDown(() => settings.interface.setPageTransitions(true));

    controller.setPageTransitions(false);

    expect(controller.pageTransitions.value, isFalse);
    expect(settings.interface.pageTransitions.value, isFalse);

    settings.interface.setPageTransitions(true);
    expect(controller.pageTransitions.value, isTrue);
  });

  test(
    'disposing during the service check writes no disposed signal',
    () async {
      final gate = Completer<void>();
      final controller = _build(control: FakeServiceControl(stateGate: gate));

      final checking = controller.refresh();
      expect(controller.stateKnown.value, isFalse);
      controller.dispose();
      gate.complete();

      await expectLater(checking, completes);
      expect(controller.stateKnown.peek(), isFalse);
      expect(controller.serviceState.peek(), ServiceState.unsupported);
    },
  );

  test('disposing during an install writes no disposed signal', () async {
    final gate = Completer<void>();
    final controller = _build(control: FakeServiceControl(actionGate: gate));

    final installing = controller.install();
    controller.dispose();
    gate.complete();

    await expectLater(installing, completes);
    expect(
      controller.installProgress.peek(),
      0.25,
      reason: 'the late progress report is dropped',
    );
    expect(controller.installing.peek(), isTrue);
    expect(controller.busy.peek(), isTrue);
  });

  test('disposing during a service action writes no disposed signal', () async {
    final gate = Completer<void>();
    final controller = _build(control: FakeServiceControl(actionGate: gate));

    final starting = controller.start();
    expect(controller.busy.value, isTrue);
    controller.dispose();
    gate.complete();

    await expectLater(starting, completes);
    expect(controller.busy.peek(), isTrue, reason: 'the finally is guarded');
  });

  test('a service action that fails after dispose is not reported', () async {
    final gate = Completer<void>();
    final messages = <String>[];
    final controller = _build(
      control: FakeServiceControl(actionGate: gate, fail: true),
      messages: messages,
    );

    final stopping = controller.stop();
    controller.dispose();
    gate.complete();

    await expectLater(stopping, completes);
    expect(messages, isEmpty);
    expect(controller.busy.peek(), isTrue);
  });

  test('disposing while switching writes no disposed signal', () async {
    await seedNetworks();
    final backend = FakeBackend()
      ..started['n1'] = (Network()..networkName = 'alpha');
    final asked = Completer<void>();
    final confirm = Completer<bool>();
    final messages = <String>[];
    final controller = _build(
      control: FakeServiceControl(),
      backend: backend,
      messages: messages,
      stop: (_, _) {
        asked.complete();
        return confirm.future;
      },
    );
    addTearDown(controller.dispose);
    await controller.refresh();

    final switching = controller.select(BackendKind.service);
    await asked.future;
    controller.dispose();
    confirm.complete(false);

    await expectLater(switching, completes);
    expect(controller.busy.peek(), isTrue, reason: 'the finally is guarded');
    expect(messages, isEmpty);
  });

  test(
    'disposing during the version probe writes no disposed signal',
    () async {
      final entered = Completer<void>();
      final gate = Completer<void>();
      final controller = _build(
        control: FakeServiceControl(),
        probe: () async {
          entered.complete();
          await gate.future;
          return 7;
        },
      );

      // The service answers first, so the refresh is parked in the version
      // probe, not in the service check.
      final refreshing = controller.refresh();
      await entered.future;
      expect(controller.serviceState.value, ServiceState.running);
      expect(
        controller.stateKnown.value,
        isTrue,
        reason: 'the page shows the state while the version is still coming',
      );
      controller.dispose();
      gate.complete();

      await expectLater(refreshing, completes);
      expect(
        controller.runningVersion.peek(),
        isNull,
        reason: 'the probe result is not written after dispose',
      );
      expect(controller.stateKnown.peek(), isTrue, reason: 'it landed first');
    },
  );

  test('a probe that outlives the version signal is not reported', () async {
    final entered = Completer<void>();
    final gate = Completer<void>();
    final messages = <String>[];
    final controller = _build(
      control: FakeServiceControl(),
      messages: messages,
      probe: () async {
        entered.complete();
        await gate.future;
        return 7;
      },
    );
    addTearDown(controller.dispose);

    final refreshing = controller.refresh();
    await entered.future;
    // The signal the late probe result targets is gone, though the controller
    // itself still is. The write must be skipped, not thrown and swallowed as
    // a service failure.
    controller.runningVersion.dispose();
    gate.complete();

    await expectLater(refreshing, completes);
    expect(controller.runningVersion.peek(), isNull);
    expect(messages, isEmpty);
  });

  test('the shared status signals outlive the controller', () async {
    final controller = _build(control: FakeServiceControl());
    await controller.refresh();

    controller.dispose();

    expect(backend_signals.backendKind.disposed, isFalse);
    expect(backend_signals.backendStatus.disposed, isFalse);
    expect(backend_signals.backendKind.value, BackendKind.ffi);
    expect(backend_signals.backendStatus.value, isNotNull);
  });

  test('refresh asks the backend for one more check', () async {
    final backend = _UnreachableBackend();
    final controller = _build(control: FakeServiceControl(), backend: backend);
    addTearDown(controller.dispose);

    await controller.refresh();

    expect(backend.retries, 1);
  });

  test(
    'an answering probe clears the status an update left unreachable',
    () async {
      // An update restarted the service: the check the refresh makes lands
      // while it is still coming back, and the version probe, a moment later,
      // is the first thing to find it listening again.
      final status = signal(BackendStatus.unavailable);
      final backend = _StatusBackend(status);
      final back = Completer<void>();
      final version = Completer<int?>();
      backend.afterCheck = (checks) {
        if (checks > 1) status.value = BackendStatus.ready;
        if (checks > 1 && !back.isCompleted) back.complete();
      };
      final controller = _build(
        control: FakeServiceControl(),
        backend: backend,
        probe: () => version.future,
      );
      addTearDown(controller.dispose);

      await controller.install();
      expect(controller.status.value, BackendStatus.unavailable);

      version.complete(7);
      await back.future;

      expect(controller.runningVersion.value, 7);
      expect(backend.retries, 2);
      expect(
        controller.status.value,
        BackendStatus.ready,
        reason: 'the mode row must stop calling the service unreachable',
      );
    },
  );

  test('a probe that answers nothing leaves the error standing', () async {
    final status = signal(BackendStatus.unavailable);
    final backend = _StatusBackend(status);
    final controller = _build(
      control: FakeServiceControl(),
      backend: backend,
      probe: () async => null,
    );
    addTearDown(controller.dispose);

    await controller.refresh();
    await pumpEventQueue();

    expect(controller.status.value, BackendStatus.unavailable);
    expect(backend.retries, 1, reason: 'nothing proved the service is back');
  });

  test('a connected backend is not checked again after the probe', () async {
    final backend = _StatusBackend(signal(BackendStatus.ready));
    final controller = _build(
      control: FakeServiceControl(),
      backend: backend,
      probe: () async => 7,
    );
    addTearDown(controller.dispose);

    await controller.refresh();
    await pumpEventQueue();

    expect(backend.retries, 1, reason: 'the refresh check was enough');
  });

  test('an unreachable service does not block switching back', () async {
    final backend = _UnreachableBackend();
    final global = backend_signals.backend as Signal<NetworkBackend>;
    final previous = global.value;
    global.value = backend;
    final messages = <String>[];
    var asked = 0;
    final controller = _build(
      control: FakeServiceControl(),
      backend: backend,
      messages: messages,
      stop: (_, _) async {
        asked++;
        return true;
      },
    );
    addTearDown(() {
      controller.dispose();
      global.value = previous;
    });

    await controller.select(BackendKind.ffi);

    expect(global.value.kind, BackendKind.ffi, reason: 'the switch happened');
    expect(messages, isEmpty, reason: 'the switch is not a failure');
    expect(asked, 0, reason: 'it cannot say what it runs');
  });

  group('select()', () {
    void installGlobalBackend(FakeBackend backend) =>
        (backend_signals.backend as Signal<NetworkBackend>).value = backend;

    FakeBackend runningBackend(Iterable<String> names) {
      final backend = FakeBackend();
      for (final name in names) {
        backend.started[name] = Network()..networkName = name;
      }
      return backend;
    }

    Future<BackendSettingsController> selectable(
      FakeBackend backend, {
      required Future<bool> Function(BackendKind kind, int count) confirm,
      required List<String> messages,
    }) async {
      installGlobalBackend(backend);
      addTearDown(() async {
        await backend_signals.backend.value.dispose();
        (backend_signals.backend as Signal<NetworkBackend>).value =
            FfiBackend();
      });

      final controller = _build(
        control: FakeServiceControl(),
        backend: backend,
        stop: confirm,
        messages: messages,
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      return controller;
    }

    test('keeps the networks running when the switch is declined', () async {
      await seedNetworks();
      final messages = <String>[];
      final backend = runningBackend(['n1', 'n2']);
      final asked = <(BackendKind, int)>[];
      final controller = await selectable(
        backend,
        messages: messages,
        confirm: (kind, count) async {
          asked.add((kind, count));
          return false;
        },
      );

      await controller.select(BackendKind.service);

      expect(asked, [(BackendKind.service, 2)]);
      expect(backend.stopped, isEmpty);
      expect(backend_signals.backend.value.kind, BackendKind.ffi);
      expect(messages, isEmpty);
    });

    test('stops the running networks before switching', () async {
      await seedNetworks();
      final messages = <String>[];
      final backend = runningBackend(['n1', 'n2']);
      final controller = await selectable(
        backend,
        messages: messages,
        confirm: (_, _) async => true,
      );

      await controller.select(BackendKind.service);

      expect(backend.stopped, unorderedEquals(['n1', 'n2']));
      expect(backend_signals.backend.value.kind, BackendKind.service);
      expect(messages, isEmpty);
    });

    test('reports a stop that fails and does not switch', () async {
      await seedNetworks();
      final messages = <String>[];
      final backend = _StubbornBackend()
        ..started['n1'] = (Network()..networkName = 'alpha');
      final controller = await selectable(
        backend,
        messages: messages,
        confirm: (_, _) async => true,
      );

      await controller.select(BackendKind.service);

      expect(
        messages.single,
        startsWith('Could not stop the running networks:'),
      );
      expect(backend_signals.backend.value.kind, BackendKind.ffi);
    });
  });
}

/// A [FakeBackend] whose instances refuse to stop.
class _StubbornBackend extends FakeBackend {
  @override
  Future<void> stop(List<String> names) =>
      Future<void>.error(StateError('the networks are stuck'));
}

/// A service backend that cannot be reached, and counts its checks.
class _UnreachableBackend extends FakeBackend {
  @override
  BackendKind get kind => BackendKind.service;

  final _status = signal(BackendStatus.unavailable);

  @override
  ReadonlySignal<BackendStatus> get status => _status;

  /// How often [retry] was called.
  int retries = 0;

  @override
  Future<void> retry() async {
    retries++;
  }

  @override
  Future<Map<String, Map<String, Object?>>> collectInfos() async {
    throw const ServiceUnavailableException('gone');
  }
}

/// A service backend whose status the test sets, and that counts its checks.
class _StatusBackend extends FakeBackend {
  _StatusBackend(this._status);

  final Signal<BackendStatus> _status;

  /// Runs after each check, so a test can say what the next one finds.
  void Function(int checks)? afterCheck;

  /// How often [retry] was called.
  int retries = 0;

  @override
  BackendKind get kind => BackendKind.service;

  @override
  ReadonlySignal<BackendStatus> get status => _status;

  @override
  Future<void> retry() async {
    retries++;
    afterCheck?.call(retries);
  }
}

BackendSettingsController _build({
  required ServiceControl control,
  NetworkBackend? backend,
  Future<bool> Function(BackendKind kind, int count)? stop,
  Future<int?> Function()? probe,
  List<String>? messages,
}) => BackendSettingsController(
  showMessage: (messages ?? []).add,
  confirmStopNetworks: stop ?? (_, _) async => true,
  control: control,
  probeVersion: probe ?? () async => 1,
  backend: backend == null ? null : signal<NetworkBackend>(backend),
);
