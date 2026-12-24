import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:yukari/controllers/networks/network_editor_controller.dart';
import 'package:yukari/l10n/l10n.dart';
import 'package:yukari/signals/instance_logs.dart';
import 'package:yukari/signals/instances.dart';
import 'package:yukari/signals/networks.dart' as saved;
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/log_entry.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/utils/network_config_patch.dart';

import '../fake_backend.dart';
import '../networks_fixture.dart';

void main() {
  final strings = lookupAppLocalizations(const Locale('en'));

  Instance runningInstance(String name) => Instance(
    network: Network()..networkName = name,
    status: InstanceStatus.running,
    myself: null,
    peers: const [],
    events: const [],
  );

  test(
    'editing a running network stages changes without saving or restarting',
    () async {
      await seedNetworks();
      final backend = FakeBackend();
      await backend.start('n1', saved.networks.peek()['n1']!);
      await backend.start('n2', saved.networks.peek()['n2']!);
      await refreshInstances(backend);

      final controller = NetworkEditorController(
        id: 'n1',
        showMessage: (_) {},
        backend: signal<NetworkBackend>(backend),
      );
      addTearDown(controller.dispose);

      expect(controller.isRunning.value, isTrue);
      expect(controller.hasPendingChanges.value, isFalse);
      expect(controller.showRestartBar.value, isFalse);

      controller.update((n) => n.hostname = 'staged-host');
      await Future<void>.delayed(const Duration(milliseconds: 400));
      await saved.settled();

      expect(controller.working.value!.hostname, 'staged-host');
      expect(saved.networks.peek()['n1']!.hostname, isNull);
      expect((await persisted('n1')).hostname, isNull);
      expect(backend.stopped, isEmpty);
      expect(controller.hasPendingChanges.value, isTrue);
      expect(controller.showRestartBar.value, isTrue);

      // Reverting back to the saved value clears pending changes.
      controller.update((n) => n.hostname = null);
      expect(controller.hasPendingChanges.value, isFalse);
      expect(controller.showRestartBar.value, isFalse);
    },
  );

  test(
    'editing a stopped network while another runs still auto-saves',
    () async {
      await seedNetworks();
      final backend = FakeBackend();
      await backend.start('n2', saved.networks.peek()['n2']!);
      await refreshInstances(backend);

      final controller = NetworkEditorController(
        id: 'n1',
        showMessage: (_) {},
        backend: signal<NetworkBackend>(backend),
      );
      addTearDown(controller.dispose);

      controller.update((n) => n.hostname = 'auto-saved');
      expect(controller.isRunning.value, isFalse);
      expect(controller.showRestartBar.value, isFalse);

      await saved.settled();
      expect((await persisted('n1')).hostname, 'auto-saved');
      expect(backend.stopped, isEmpty);
    },
  );

  test(
    'discard reverts working copy, list signals, and bumps resetRevision',
    () async {
      await seedNetworks();
      final running = signal<Map<String, Instance>>({
        'n1': runningInstance('alpha'),
      });
      addTearDown(running.dispose);
      final controller = NetworkEditorController(
        id: 'n1',
        showMessage: (_) {},
        runningInstances: running,
      );
      addTearDown(controller.dispose);

      final initialRev = controller.resetRevision.value;
      controller.setPeer(
        Node(url: Uri.parse('tcp://relay.example.com:11010'), name: 'p1'),
      );
      controller.setListener(ListenerList.local, 'tcp://0.0.0.0:11010');
      controller.setDnsZone(DnsZone(origin: 'corp.local'));
      expect(controller.hasPendingChanges.value, isTrue);

      controller.discard();

      expect(controller.hasPendingChanges.value, isFalse);
      expect(controller.showRestartBar.value, isFalse);
      expect(controller.nodes.value, isEmpty);
      expect(controller.listeners.value, isEmpty);
      expect(controller.dnsZones.value, isEmpty);
      expect(controller.resetRevision.value, initialRev + 1);
    },
  );

  test(
    'saveAndRestart persists and restarts only the current network',
    () async {
      await seedNetworks();
      final backend = FakeBackend();
      await backend.start('n1', saved.networks.peek()['n1']!);
      await backend.start('n2', saved.networks.peek()['n2']!);
      await refreshInstances(backend);
      seedInstanceLogs('n1', [
        LogEntry.parse(
          '{"time":"2024-01-01T00:00:00Z","event":"TunDeviceReady"}',
        ),
      ]);
      addTearDown(() => clearInstanceLogs('n1'));

      final controller = NetworkEditorController(
        id: 'n1',
        showMessage: (_) {},
        backend: signal<NetworkBackend>(backend),
      );
      addTearDown(controller.dispose);

      controller.update((n) => n.hostname = 'restarted-host');
      expect(await controller.saveAndRestart(), isTrue);

      expect(backend.stopped, ['n1']);
      expect(backend.started.keys, containsAll(['n1', 'n2']));
      expect(backend.started['n1']!.hostname, 'restarted-host');
      expect((await persisted('n1')).hostname, 'restarted-host');
      expect(instanceLogs('n1').value, isEmpty);
      expect(controller.hasPendingChanges.value, isFalse);
      expect(controller.showRestartBar.value, isFalse);
    },
  );

  test('saveAndRestart respects TUN permission denial and elevation', () async {
    await seedNetworks();
    final backend = FakeBackend()..access = TunAccess.denied;
    await backend.start('n1', saved.networks.peek()['n1']!);
    await refreshInstances(backend);
    final warnings = <Network>[];

    final controller = NetworkEditorController(
      id: 'n1',
      showMessage: (_) {},
      backend: signal<NetworkBackend>(backend),
      showTunPermissionWarning: (network) async => warnings.add(network),
    );
    addTearDown(controller.dispose);

    controller.update((n) => n.hostname = 'blocked');
    expect(await controller.saveAndRestart(), isFalse);
    expect(backend.stopped, isEmpty);
    expect((await persisted('n1')).hostname, isNull);
    expect(warnings, isEmpty);

    backend.access = TunAccess.elevationRequired;
    expect(await controller.saveAndRestart(), isFalse);
    expect(warnings.single.hostname, 'blocked');
    expect(backend.stopped, isEmpty);
  });

  test('saveAndRestart rolls back saved config if stop fails', () async {
    await seedNetworks();
    final backend = _FailingStopBackend();
    await backend.start('n1', saved.networks.peek()['n1']!);
    await refreshInstances(backend);
    final messages = <String>[];

    final controller = NetworkEditorController(
      id: 'n1',
      showMessage: messages.add,
      backend: signal<NetworkBackend>(backend),
    );
    addTearDown(controller.dispose);

    controller.update((n) => n.hostname = 'failed-stop');
    expect(await controller.saveAndRestart(), isFalse);

    expect((await persisted('n1')).hostname, isNull);
    expect(controller.working.value!.hostname, 'failed-stop');
    expect(controller.hasPendingChanges.value, isTrue);
    expect(controller.showRestartBar.value, isTrue);
    expect(
      messages.single,
      contains(strings.controllerNetworkStop('alpha', '')),
    );
  });

  test(
    'saveAndRestart keeps draft and does not stop if store write fails',
    () async {
      final store = await seedWith({'n1': Network()..networkName = 'alpha'});
      final backend = FakeBackend();
      await backend.start('n1', saved.networks.peek()['n1']!);
      await refreshInstances(backend);
      await store.file.delete();
      await Directory(store.file.path).create();
      final messages = <String>[];

      final controller = NetworkEditorController(
        id: 'n1',
        showMessage: messages.add,
        backend: signal<NetworkBackend>(backend),
      );
      addTearDown(controller.dispose);

      controller.update((n) => n.hostname = 'write-fail');
      expect(await controller.saveAndRestart(), isFalse);

      expect(backend.stopped, isEmpty);
      expect(controller.working.value!.hostname, 'write-fail');
      expect(messages.single, startsWith(strings.controllerSave('')));

      await Directory(store.file.path).delete();
    },
  );

  test(
    'saveAndRestart reports start failure and keeps updated config saved',
    () async {
      await seedNetworks();
      final backend = FakeBackend();
      await backend.start('n1', saved.networks.peek()['n1']!);
      await refreshInstances(backend);
      backend.startError = Exception('tun error');
      final messages = <String>[];

      final controller = NetworkEditorController(
        id: 'n1',
        showMessage: messages.add,
        backend: signal<NetworkBackend>(backend),
      );
      addTearDown(controller.dispose);

      controller.update((n) => n.hostname = 'start-fail');
      expect(await controller.saveAndRestart(), isFalse);

      expect((await persisted('n1')).hostname, 'start-fail');
      expect(backend.stopped, ['n1']);
      expect(
        messages.single,
        contains(strings.controllerNetworkRun('alpha', '')),
      );
    },
  );

  test(
    'external stop flushes staged edits and disposal drops unapplied edits',
    () async {
      await seedNetworks();
      final running = signal<Map<String, Instance>>({
        'n1': runningInstance('alpha'),
      });
      addTearDown(running.dispose);

      final disposedEditor = NetworkEditorController(
        id: 'n1',
        showMessage: (_) {},
        runningInstances: running,
      );
      disposedEditor.update((n) => n.hostname = 'discarded-on-dispose');
      disposedEditor.dispose();
      await saved.settled();
      expect((await persisted('n1')).hostname, isNull);

      final liveEditor = NetworkEditorController(
        id: 'n1',
        showMessage: (_) {},
        runningInstances: running,
      );
      addTearDown(liveEditor.dispose);
      liveEditor.update((n) => n.hostname = 'flushed-on-stop');
      running.value = const {};
      await saved.settled();
      expect((await persisted('n1')).hostname, 'flushed-on-stop');
    },
  );

  test('discard on a stopped network bumps resetRevision without reverting working', () async {
    await seedNetworks();
    final controller = NetworkEditorController(id: 'n1', showMessage: (_) {});
    addTearDown(controller.dispose);

    controller.update((n) => n.hostname = 'accepted-host');
    final initialRev = controller.resetRevision.value;

    controller.discard();

    expect(controller.resetRevision.value, initialRev + 1);
    expect(controller.working.value!.hostname, 'accepted-host');
  });

  test('pendingApplyKind and canHotApply track hot, local-only, restart, and failed states', () async {
    await seedNetworks();
    final backend = FakeBackend();
    await backend.start('n1', saved.networks.peek()['n1']!);
    await refreshInstances(backend);
    final running = signal<Map<String, Instance>>({
      'n1': runningInstance('alpha'),
    });
    addTearDown(running.dispose);

    final controller = NetworkEditorController(
      id: 'n1',
      showMessage: (_) {},
      backend: signal<NetworkBackend>(backend),
      runningInstances: running,
    );
    addTearDown(controller.dispose);

    expect(controller.pendingApplyKind.value, NetworkApplyKind.none);
    expect(controller.canHotApply.value, isFalse);

    controller.update((n) => n.autoStart = true);
    expect(controller.pendingApplyKind.value, NetworkApplyKind.localOnly);
    expect(controller.canHotApply.value, isTrue);

    controller.update((n) => n.hostname = 'hot-host');
    expect(controller.pendingApplyKind.value, NetworkApplyKind.hotPatch);
    expect(controller.canHotApply.value, isTrue);

    // Failed instance forces restart for hot-patchable edits.
    running.value = {
      'n1': Instance(
        network: Network()..networkName = 'alpha',
        status: InstanceStatus.failed,
        myself: null,
        peers: const [],
        events: const [],
      ),
    };
    expect(controller.pendingApplyKind.value, NetworkApplyKind.restartRequired);
    expect(controller.canHotApply.value, isFalse);

    running.value = {'n1': runningInstance('alpha')};
    expect(controller.canHotApply.value, isTrue);

    // Adding ipv4 forces restart; reverting it restores hot-apply.
    controller.update((n) => n.ipv4 = '10.144.0.9/24');
    expect(controller.pendingApplyKind.value, NetworkApplyKind.restartRequired);
    expect(controller.canHotApply.value, isFalse);

    controller.update((n) => n.ipv4 = null);
    expect(controller.pendingApplyKind.value, NetworkApplyKind.hotPatch);
    expect(controller.canHotApply.value, isTrue);
  });

  test('applyChanges hot-patches without stopping, clearing logs, or checking TUN access', () async {
    await seedNetworks();
    final backend = FakeBackend()..access = TunAccess.denied;
    await backend.start('n1', saved.networks.peek()['n1']!);
    await refreshInstances(backend);
    seedInstanceLogs('n1', [
      LogEntry.parse(
        '{"time":"2024-01-01T00:00:00Z","event":"TunDeviceReady"}',
      ),
    ]);
    addTearDown(() => clearInstanceLogs('n1'));

    final controller = NetworkEditorController(
      id: 'n1',
      showMessage: (_) {},
      backend: signal<NetworkBackend>(backend),
    );
    addTearDown(controller.dispose);

    // Hot patch
    controller.update((n) => n.hostname = 'live-host');
    expect(await controller.applyChanges(), isTrue);
    expect(backend.stopped, isEmpty);
    expect(backend.patched, hasLength(1));
    expect((await persisted('n1')).hostname, 'live-host');
    expect(instanceLogs('n1').value, hasLength(1));
    expect(controller.hasPendingChanges.value, isFalse);
    expect(controller.showRestartBar.value, isFalse);

    // Local-only edit
    controller.update((n) => n.autoStart = true);
    expect(await controller.applyChanges(), isTrue);
    expect(backend.stopped, isEmpty);
    expect(backend.patched, hasLength(2));
    expect(backend.patched.last.patch, isNull);
    expect((await persisted('n1')).autoStart, isTrue);
    expect(instanceLogs('n1').value, hasLength(1));
  });

  test(
    'applyChanges rolls back saved config and keeps draft when hot-patch fails',
    () async {
      await seedNetworks();
      final backend = FakeBackend()..patchError = Exception('port busy');
      await backend.start('n1', saved.networks.peek()['n1']!);
      await refreshInstances(backend);
      final messages = <String>[];

      final controller = NetworkEditorController(
        id: 'n1',
        showMessage: messages.add,
        backend: signal<NetworkBackend>(backend),
      );
      addTearDown(controller.dispose);

      controller.update((n) => n.hostname = 'fail-hot');
      expect(await controller.applyChanges(), isFalse);
      expect((await persisted('n1')).hostname, isNull);
      expect(controller.working.value!.hostname, 'fail-hot');
      expect(controller.hasPendingChanges.value, isTrue);
      expect(controller.showRestartBar.value, isTrue);
      expect(
        messages.single,
        contains(strings.controllerNetworkPatch('alpha', '')),
      );
    },
  );

  test(
    'applyChanges delegates restart-required edits to saveAndRestart',
    () async {
      await seedNetworks();
      final backend = FakeBackend();
      await backend.start('n1', saved.networks.peek()['n1']!);
      await refreshInstances(backend);

      final controller = NetworkEditorController(
        id: 'n1',
        showMessage: (_) {},
        backend: signal<NetworkBackend>(backend),
      );
      addTearDown(controller.dispose);

      controller.update((n) => n.networkName = 'alpha-renamed');
      expect(controller.canHotApply.value, isFalse);
      expect(await controller.applyChanges(), isTrue);
      expect(backend.stopped, ['n1']);
      expect(backend.patched, isEmpty);
      expect((await persisted('n1')).networkName, 'alpha-renamed');
    },
  );

  test(
    'pendingApplyKind stays stable on polls with unchanged instance status',
    () async {
      await seedNetworks();
      final running = signal<Map<String, Instance>>({
        'n1': runningInstance('alpha'),
      });
      addTearDown(running.dispose);

      final controller = NetworkEditorController(
        id: 'n1',
        showMessage: (_) {},
        runningInstances: running,
      );
      addTearDown(controller.dispose);

      var notifications = 0;
      final stop = effect(() {
        controller.canHotApply.value;
        notifications++;
      });
      addTearDown(stop);

      controller.update((n) => n.hostname = 'hot-host');
      expect(controller.pendingApplyKind.value, NetworkApplyKind.hotPatch);
      final notificationsAfterEdit = notifications;

      // Simulate a 2-second poll replacing the map with fresh Instance objects
      // while status remains running.
      running.value = {
        'n1': Instance(
          network: Network()..networkName = 'alpha',
          status: InstanceStatus.running,
          version: '2.4.6',
          myself: null,
          peers: const [],
          events: const [],
        ),
      };
      expect(notifications, notificationsAfterEdit);
      expect(controller.pendingApplyKind.value, NetworkApplyKind.hotPatch);

      // Changing status to failed switches apply kind and notifies subscribers.
      running.value = {
        'n1': Instance(
          network: Network()..networkName = 'alpha',
          status: InstanceStatus.failed,
          myself: null,
          peers: const [],
          events: const [],
        ),
      };
      expect(
        controller.pendingApplyKind.value,
        NetworkApplyKind.restartRequired,
      );
      expect(notifications, notificationsAfterEdit + 1);
    },
  );

  test(
    'controller manages form validity signals and validity input watcher',
    () async {
      await seedNetworks();
      final controller = NetworkEditorController(id: 'n1', showMessage: (_) {});
      expect(controller.basicValid.value, isTrue);
      expect(controller.advancedValid.value, isTrue);

      var notifications = 0;
      final stop = controller.watchValidityInputs(() => notifications++);
      final initial = notifications;

      controller.update((n) => n.dhcp = false);
      expect(notifications, initial + 1);
      controller.resetRevision.value++;
      expect(notifications, initial + 2);

      controller.setFormValidity(basic: false, advanced: true);
      expect(controller.basicValid.value, isFalse);
      expect(controller.advancedValid.value, isTrue);

      stop();
      controller.resetRevision.value++;
      expect(notifications, initial + 2);

      controller.dispose();
      // Calls after disposal are ignored cleanly.
      controller.setFormValidity(basic: true, advanced: false);
    },
  );
}

class _FailingStopBackend extends FakeBackend {
  @override
  Future<void> stop(List<String> ids) async {
    throw Exception('stop boom');
  }
}
