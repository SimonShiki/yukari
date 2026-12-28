import 'dart:async';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:signals/signals.dart';
import 'package:yukari/controllers/networks/network_instance_controller.dart';
import 'package:yukari/controllers/networks/network_page_controller.dart';
import 'package:yukari/l10n/l10n.dart';
import 'package:yukari/share/share_bundle.dart';
import 'package:yukari/share/share_document.dart';
import 'package:yukari/share/share_routes.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari/signals/instance_logs.dart';
import 'package:yukari/signals/instances.dart';
import 'package:yukari/signals/networks.dart' as saved;
import 'package:yukari/utils/file_read.dart';
import 'package:yukari_core/utils/easytier_config_serializer.dart';

import '../fake_backend.dart';
import '../networks_fixture.dart';

void main() {
  final strings = lookupAppLocalizations(const Locale('en'));

  NetworkPageController build({
    required FakeBackend backend,
    required List<String> messages,
    List<String>? navigated,
    List<String>? pushed,
    Future<bool> Function(List<Network>)? confirmDelete,
    List<Network>? warnings,
    bool Function()? invalidInput,
    Future<bool> Function()? confirmDiscardDialog,
    bool Function()? pendingChanges,
    Future<bool> Function()? confirmDiscardPendingDialog,
    Future<PickedConfig?> Function()? pickConfig,
    Future<bool> Function(String, String)? saveExportFile,
    void Function(String)? validateConfig,
    bool Function()? isWide,
  }) => NetworkPageController(
    navigate: (route, id) => navigated?.add(id == null ? route : '$route:$id'),
    pushRoute: pushed?.add,
    showMessage: messages.add,
    confirmDelete: confirmDelete ?? (_) async => true,
    showTunPermissionWarning: (network) async => warnings?.add(network),
    backend: backend,
    invalidInput: invalidInput,
    confirmDiscardDialog: confirmDiscardDialog,
    pendingChanges: pendingChanges,
    confirmDiscardPendingDialog: confirmDiscardPendingDialog,
    pickConfig: pickConfig,
    saveExportFile: saveExportFile,
    validateConfig: validateConfig,
    isWide: isWide,
  );

  test('refresh collects instances, and the cards start unknown', () async {
    await seedNetworks();
    final controller = build(backend: FakeBackend(), messages: <String>[]);
    controller.start();
    addTearDown(controller.dispose);

    expect(controller.cards.value.map((card) => card.status), [
      InstanceStatus.unknown,
      InstanceStatus.unknown,
    ]);

    await controller.refresh();

    expect(controller.loaded.value, isTrue);
    expect(controller.refreshError.value, isNull);
    expect(controller.cards.value.map((card) => card.running), [false, false]);
    expect(controller.cards.value.map((card) => card.status), [
      InstanceStatus.stopped,
      InstanceStatus.stopped,
    ]);
    expect(controller.cards.value.map((card) => card.name), ['alpha', 'beta']);
  });

  test('starts and stops through the backend', () async {
    await seedNetworks();
    final backend = FakeBackend();
    final controller = build(backend: backend, messages: <String>[]);
    controller.start();
    addTearDown(controller.dispose);
    await controller.refresh();

    await controller.toggle('n1', true);

    expect(backend.started.keys, ['n1']);
    await controller.refresh();
    expect(controller.instances.value.keys, ['n1']);
    expect(controller.cards.value.first.status, InstanceStatus.running);
    expect(controller.cards.value.first.onToggle, isNotNull);
    expect(controller.selectionRunning.value, isTrue);

    await controller.toggle('n1', false);
    await controller.refresh();

    expect(backend.stopped, ['n1']);
    expect(controller.instances.value, isEmpty);
  });

  test('a card shares its network over QR above the shell', () async {
    await seedNetworks();
    final pushed = <String>[];
    final controller = build(
      backend: FakeBackend(),
      messages: <String>[],
      pushed: pushed,
    );
    controller.start();
    addTearDown(controller.dispose);

    controller.cards.value.first.onShare();
    controller.receiveByQr();

    expect(pushed, [shareSendPath(ShareKind.network, 'n1'), shareReceivePath]);
  });

  test(
    'the share actions fall back to navigating without a push route',
    () async {
      await seedNetworks();
      final navigated = <String>[];
      final controller = build(
        backend: FakeBackend(),
        messages: <String>[],
        navigated: navigated,
      );
      controller.start();
      addTearDown(controller.dispose);

      controller.cards.value.first.onShare();
      controller.receiveByQr();

      expect(navigated, [
        shareSendPath(ShareKind.network, 'n1'),
        shareReceivePath,
      ]);
    },
  );

  test('nothing can be selected while no network exists', () async {
    await seedWith({});
    final controller = build(backend: FakeBackend(), messages: <String>[]);
    controller.start();
    addTearDown(controller.dispose);

    expect(controller.canSelect, isFalse);
  });

  test('the selection counts, toggles and selects everything', () async {
    await seedNetworks();
    final controller = build(backend: FakeBackend(), messages: <String>[]);
    controller.start();
    addTearDown(controller.dispose);
    final selection = controller.selection;

    expect(controller.canSelect, isTrue);
    expect(selection.selecting.value, isFalse);

    selection.enter();
    expect(selection.selecting.value, isTrue);
    // Selection always starts empty.
    expect(selection.orderedSelection, isEmpty);

    selection.toggle('n2');
    selection.toggle('n1');
    expect(selection.count.value, 2);
    // Ordered as the list shows them, not as they were tapped.
    expect(selection.orderedSelection, ['n1', 'n2']);
    expect(selection.allSelected.value, isTrue);

    selection.toggle('n1');
    expect(selection.count.value, 1);
    expect(selection.allSelected.value, isFalse);

    selection.toggleAll();
    expect(selection.count.value, 2);
    selection.toggleAll();
    expect(selection.ids.value, isEmpty);

    selection.exit();
    expect(selection.selecting.value, isFalse);
  });

  test(
    'the selection shares as one bundle path and leaves selection',
    () async {
      await seedWith({
        'n1': shareableNetwork('alpha'),
        'n2': shareableNetwork('beta'),
      });
      final pushed = <String>[];
      final controller = build(
        backend: FakeBackend(),
        messages: <String>[],
        pushed: pushed,
      );
      controller.start();
      addTearDown(controller.dispose);

      controller.selection
        ..enter()
        ..select(['n2', 'n1']);
      controller.openSelectionShare();

      expect(pushed, [
        shareSendPaths(ShareKind.network, ['n1', 'n2']),
      ]);
      expect(controller.selection.selecting.value, isFalse);
      expect(controller.selection.ids.value, isEmpty);
    },
  );

  test('a selection past one bundle names the limit', () async {
    await seedWith({
      for (var index = 0; index <= shareMaxBundleItems; index++)
        'n$index': shareableNetwork('network-$index'),
    });
    final messages = <String>[];
    final controller = build(backend: FakeBackend(), messages: messages);
    controller.start();
    addTearDown(controller.dispose);

    controller.selection
      ..enter()
      ..toggleAll();
    expect(controller.selection.count.value, shareMaxBundleItems + 1);

    expect(controller.selectionShareRoute(), isNull);
    expect(messages, [
      strings.selectionTooMany(shareMaxBundleItems + 1, shareMaxBundleItems),
    ]);
    // The selection stays, so the user can take targets out and try again.
    expect(controller.selection.selecting.value, isTrue);
  });

  test('a selection with a network that cannot be shared reports it', () async {
    await seedWith({
      'n1': shareableNetwork('alpha'),
      'n2': Network()..networkName = 'beta',
    });
    final messages = <String>[];
    final pushed = <String>[];
    final controller = build(
      backend: FakeBackend(),
      messages: messages,
      pushed: pushed,
    );
    controller.start();
    addTearDown(controller.dispose);

    controller.selection
      ..enter()
      ..select(['n1', 'n2']);

    expect(controller.selectionShareRoute(), isNull);
    expect(messages, [strings.selectionUnavailable(1)]);
    // Nothing is pushed and the selection stays, so the user can drop the
    // network that cannot be shared.
    expect(pushed, isEmpty);
    expect(controller.selection.selecting.value, isTrue);
    expect(controller.selection.ids.value, {'n1', 'n2'});
  });

  test('records the instance events while refreshing', () async {
    await seedNetworks();
    final backend = FakeBackend(
      collected: () => {
        'n1': {'running': true},
      },
    );
    backend.pushEvent('n1', 'TunDeviceReady');
    final controller = build(backend: backend, messages: <String>[]);
    addTearDown(controller.dispose);

    await controller.refresh();

    expect(instanceLogs('n1').value.single.kind, 'TunDeviceReady');
  });

  test(
    'multiple TUN networks run concurrently and remain toggleable',
    () async {
      await seedNetworks();
      final backend = FakeBackend();
      final messages = <String>[];
      final controller = build(backend: backend, messages: messages);
      controller.start();
      addTearDown(controller.dispose);
      await controller.refresh();
      await controller.toggle('n1', true);
      await controller.refresh();

      expect(controller.cards.value.first.onToggle, isNotNull);
      expect(controller.cards.value.last.onToggle, isNotNull);
      await controller.toggle('n2', true);

      expect(messages, isEmpty);
      expect(backend.started.keys, ['n1', 'n2']);
    },
  );

  test('missing privileges are explained instead of starting', () async {
    await seedNetworks();
    final backend = FakeBackend()..access = TunAccess.elevationRequired;
    final messages = <String>[];
    final warnings = <Network>[];
    final controller = build(
      backend: backend,
      messages: messages,
      warnings: warnings,
    );
    controller.start();
    addTearDown(controller.dispose);
    await controller.refresh();

    await controller.toggle('n1', true);

    expect(warnings.map((network) => network.networkName), ['alpha']);
    expect(backend.started, isEmpty);
    expect(controller.transitions.value, isEmpty);
    expect(messages, isEmpty);
  });

  test('a denied TUN request starts nothing and says nothing', () async {
    await seedNetworks();
    final backend = FakeBackend()..access = TunAccess.denied;
    final messages = <String>[];
    final controller = build(backend: backend, messages: messages);
    controller.start();
    addTearDown(controller.dispose);
    await controller.refresh();

    await controller.toggle('n1', true);

    expect(backend.started, isEmpty);
    expect(controller.transitions.value, isEmpty);
    expect(messages, isEmpty);
  });

  test('a failed start can be retried, and its marker cleared', () async {
    await seedNetworks();
    final backend = _FlakyStartBackend();
    final controller = build(backend: backend, messages: <String>[]);
    controller.start();
    addTearDown(controller.dispose);
    await controller.refresh();

    await controller.toggle('n1', true);

    expect(backend.starts, 1);
    expect(controller.transitions.value['n1'], NetworkTransition.failed);
    expect(controller.cards.value.first.status, InstanceStatus.failed);
    // The retry stays available while the failure is on screen.
    expect(controller.cards.value.first.onToggle, isNotNull);

    await controller.toggle('n1', true);
    await controller.refresh();

    expect(backend.starts, 2);
    expect(controller.instances.value.keys, ['n1']);
    expect(controller.transitions.value.containsKey('n1'), isFalse);
    expect(controller.cards.value.first.status, InstanceStatus.running);
  });

  test('a failed refresh keeps the last state and reports it', () async {
    await seedNetworks();
    final controller = build(
      backend: CountingBackend(failCollect: true),
      messages: <String>[],
    );
    controller.start();
    addTearDown(controller.dispose);

    await controller.refresh();

    expect(
      controller.refreshError.value,
      strings.controllerRefresh('Exception: boom'),
    );
    expect(controller.instances.value, isEmpty);
    expect(controller.cards.value.first.status, InstanceStatus.unknown);
    expect(controller.cards.value.first.onToggle, isNull);
  });

  test('delete confirms first, then stops and clears the network', () async {
    await seedNetworks();
    final backend = FakeBackend(
      collected: () => {
        'n1': {'running': true},
      },
    );
    final messages = <String>[];
    final refusing = build(
      backend: backend,
      messages: messages,
      confirmDelete: (_) async => false,
    );
    addTearDown(refusing.dispose);
    await refusing.refresh();

    await refusing.delete('n1');

    expect(saved.networks.value.keys, contains('n1'));
    expect(backend.stopped, isEmpty);
    expect(refusing.deleting.value, isEmpty);

    final deleting = build(
      backend: backend,
      messages: messages,
      confirmDelete: (_) async => true,
    );
    addTearDown(deleting.dispose);
    await deleting.refresh();
    await deleting.delete('n1');

    expect(saved.networks.value.keys, ['n2']);
    expect(backend.stopped, ['n1']);
    expect(instanceLogs('n1').value, isEmpty);
    expect(deleting.instances.value, isEmpty);
    expect(messages, isEmpty);
  });

  test(
    'a delete the store refuses keeps the network and is reported',
    () async {
      final messages = <String>[];
      await seedWithFailingWrites();
      final controller = build(backend: FakeBackend(), messages: messages);
      addTearDown(controller.dispose);

      await controller.refresh();
      await controller.delete('n1');

      expect(saved.networks.value.keys, contains('n1'));
      expect(messages, [strings.controllerDeleteFailed('alpha')]);
    },
  );

  test(
    'deleting the selection asks once, then stops and clears every network',
    () async {
      await seedNetworks();
      final backend = FakeBackend(
        collected: () => {
          'n1': {'running': true},
        },
      );
      final messages = <String>[];
      final asked = <List<Network>>[];
      final controller = build(
        backend: backend,
        messages: messages,
        confirmDelete: (networks) async {
          asked.add(networks);
          return true;
        },
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      controller.selection
        ..enter()
        ..select(['n1', 'n2']);

      await controller.deleteSelection();

      expect(asked.single.map((network) => network.networkName), [
        'alpha',
        'beta',
      ]);
      // Only the selected network that runs is stopped.
      expect(backend.stopped, ['n1']);
      expect(saved.networks.value, isEmpty);
      expect(controller.deleting.value, isEmpty);
      expect(controller.selection.selecting.value, isFalse);
      expect(messages, isEmpty);
    },
  );

  test('a selection of nothing asks nothing', () async {
    await seedNetworks();
    final messages = <String>[];
    final asked = <List<Network>>[];
    final controller = build(
      backend: FakeBackend(),
      messages: messages,
      confirmDelete: (networks) async {
        asked.add(networks);
        return true;
      },
    );
    addTearDown(controller.dispose);
    await controller.refresh();
    controller.selection.enter();

    await controller.deleteSelection();

    expect(asked, isEmpty);
    expect(saved.networks.value.keys, ['n1', 'n2']);
    expect(controller.deleting.value, isEmpty);
    expect(messages, isEmpty);
  });

  test(
    'a refused selection delete keeps the networks and the selection',
    () async {
      await seedNetworks();
      final backend = FakeBackend();
      final messages = <String>[];
      final controller = build(
        backend: backend,
        messages: messages,
        confirmDelete: (_) async => false,
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      controller.selection
        ..enter()
        ..select(['n1', 'n2']);

      await controller.deleteSelection();

      expect(saved.networks.value.keys, ['n1', 'n2']);
      expect(backend.stopped, isEmpty);
      expect(controller.deleting.value, isEmpty);
      expect(controller.selection.selecting.value, isTrue);
      expect(controller.selection.ids.value, {'n1', 'n2'});
      expect(messages, isEmpty);
    },
  );

  test('a selection delete the store refuses is reported once', () async {
    final messages = <String>[];
    await seedWithFailingWrites();
    final controller = build(backend: FakeBackend(), messages: messages);
    addTearDown(controller.dispose);
    await controller.refresh();
    controller.selection
      ..enter()
      ..select(['n1', 'n2']);

    await controller.deleteSelection();

    expect(saved.networks.value.keys, ['n1', 'n2']);
    expect(messages, [strings.controllerDeleteSelectedFailed]);
    expect(controller.deleting.value, isEmpty);
  });

  test(
    'reorder reports a store failure, and moves a network otherwise',
    () async {
      final messages = <String>[];
      await seedWithFailingWrites();
      final failing = build(backend: FakeBackend(), messages: messages);
      addTearDown(failing.dispose);

      await failing.reorder(0, 2);

      expect(messages, [strings.controllerReorderFailed]);
      expect(saved.networks.value.keys.toList(), ['n1', 'n2']);

      await seedNetworks();
      final workingController = build(
        backend: FakeBackend(),
        messages: messages,
      );
      addTearDown(workingController.dispose);
      await workingController.reorder(1, 0);

      expect(saved.networks.value.keys.toList(), ['n2', 'n1']);
    },
  );

  test(
    'selection asks exactly once before invalid input is discarded',
    () async {
      await seedNetworks();
      var asked = 0;
      final controller = build(
        backend: FakeBackend(),
        messages: <String>[],
        invalidInput: () => true,
        confirmDiscardDialog: () async {
          asked++;
          return false;
        },
      );
      controller.start();
      addTearDown(controller.dispose);
      expect(controller.selectedId.value, 'n1');

      expect(await controller.select('n2'), isFalse);
      expect(asked, 1);
      expect(controller.selectedId.value, 'n1');
    },
  );

  test('a clean selection changes without asking', () async {
    await seedNetworks();
    var asked = 0;
    final controller = build(
      backend: FakeBackend(),
      messages: <String>[],
      invalidInput: () => false,
      confirmDiscardDialog: () async {
        asked++;
        return true;
      },
    );
    controller.start();
    addTearDown(controller.dispose);

    expect(await controller.select('n2'), isTrue);
    expect(controller.selectedId.value, 'n2');
    expect(asked, 0);
  });

  test('selection follows the saved networks', () async {
    await seedNetworks();
    final controller = build(backend: FakeBackend(), messages: <String>[]);
    controller.start();
    addTearDown(controller.dispose);

    expect(controller.selectedId.value, 'n1');
    await saved.deleteNetwork('n1');
    expect(controller.selectedId.value, 'n2');
    await saved.deleteNetwork('n2');
    expect(controller.selectedId.value, isNull);
  });

  test('the wide pane never loses its selection', () async {
    await seedNetworks();
    var asked = 0;
    final controller = build(
      backend: FakeBackend(),
      messages: <String>[],
      isWide: () => true,
      invalidInput: () => true,
      confirmDiscardDialog: () async {
        asked++;
        return true;
      },
    );
    controller.start();
    addTearDown(controller.dispose);
    expect(controller.selectedId.value, 'n1');

    // A rebuilt list that re-emits "nothing selected" must not drop the pane
    // or ask about the editor it would leave.
    expect(await controller.select(null), isTrue);

    expect(controller.selectedId.value, 'n1');
    expect(asked, 0);
  });

  test('the wide pane is edited and logged in place', () async {
    await seedNetworks();
    final navigated = <String>[];
    final controller = build(
      backend: FakeBackend(
        collected: () => {
          'n1': {'running': true},
        },
      ),
      messages: <String>[],
      navigated: navigated,
      isWide: () => true,
    );
    controller.start();
    addTearDown(controller.dispose);
    await controller.refresh();

    await controller.edit('n2');

    expect(controller.selectedId.value, 'n2');
    expect(navigated, isEmpty);

    await controller.log('n1');

    expect(controller.selectedId.value, 'n1');
    expect(controller.instanceTab.value, InstanceTab.logs);
    expect(navigated, isEmpty);
  });

  test('narrow windows navigate for edit and log', () async {
    await seedNetworks();
    final navigated = <String>[];
    final controller = build(
      backend: FakeBackend(
        collected: () => {
          'n1': {'running': true},
        },
      ),
      messages: <String>[],
      navigated: navigated,
      isWide: () => false,
    );
    controller.start();
    addTearDown(controller.dispose);
    await controller.refresh();

    await controller.edit('n2');
    await controller.log('n1');

    expect(navigated, ['network-edit:n2', 'network-logs:n1']);
    expect(controller.selectedId.value, 'n1');
    expect(controller.instanceTab.value, InstanceTab.peers);
  });

  test('edit and log follow the running state', () async {
    await seedNetworks();
    final navigated = <String>[];
    final controller = build(
      backend: FakeBackend(),
      messages: <String>[],
      navigated: navigated,
    );
    controller.start();
    addTearDown(controller.dispose);
    await controller.refresh();

    controller.log('n1');
    controller.edit('n1');
    controller.openDetail('n1');
    controller.createManually();
    expect(navigated, [
      'network-edit:n1',
      'network-edit:n1',
      '/networks/create',
    ]);

    navigated.clear();
    await controller.toggle('n1', true);
    await controller.refresh();
    await controller.edit('n1');
    await controller.log('n1');
    controller.openDetail('n1');
    expect(navigated, [
      'network-edit:n1',
      'network-logs:n1',
      'network-instance:n1',
    ]);
  });

  test('edit is blocked while starting, stopping, or deleting', () async {
    await seedNetworks();
    final navigated = <String>[];
    final controller = build(
      backend: FakeBackend(),
      messages: <String>[],
      navigated: navigated,
    );
    controller.start();
    addTearDown(controller.dispose);
    await controller.refresh();

    controller.transitions.value = {'n1': NetworkTransition.starting};
    await controller.edit('n1');
    controller.transitions.value = {'n1': NetworkTransition.stopping};
    await controller.edit('n1');
    controller.transitions.value = {};
    controller.deleting.value = {'n1'};
    await controller.edit('n1');

    expect(navigated, isEmpty);
  });

  test(
    'wide pane edits running network and guards leaving pending changes',
    () async {
      await seedNetworks();
      var hasPending = false;
      var asked = 0;
      var allowDiscard = false;
      final controller = build(
        backend: FakeBackend(
          collected: () => {
            'n1': {'running': true},
          },
        ),
        messages: <String>[],
        isWide: () => true,
        pendingChanges: () => hasPending,
        confirmDiscardPendingDialog: () async {
          asked++;
          return allowDiscard;
        },
      );
      controller.start();
      addTearDown(controller.dispose);
      await controller.refresh();

      await controller.edit('n1');
      expect(controller.selectedId.value, 'n1');
      expect(controller.editingRunningId.value, 'n1');

      hasPending = true;
      expect(await controller.closeRunningEditor(), isFalse);
      expect(asked, 1);
      expect(controller.editingRunningId.value, 'n1');

      expect(await controller.select('n2'), isFalse);
      expect(asked, 2);
      expect(controller.selectedId.value, 'n1');

      await controller.log('n1');
      expect(asked, 3);
      expect(controller.editingRunningId.value, 'n1');

      allowDiscard = true;
      expect(await controller.closeRunningEditor(), isTrue);
      expect(controller.editingRunningId.value, isNull);
    },
  );

  test('imports a picked config', () async {
    await seedNetworks();
    final messages = <String>[];
    final controller = build(
      backend: FakeBackend(),
      messages: messages,
      pickConfig: () async => const PickedConfig(
        name: 'imported.toml',
        content: '[network_identity]\nnetwork_name = "imported"\n',
      ),
      validateConfig: (_) {},
    );
    addTearDown(controller.dispose);

    await controller.importFromFile();
    await saved.settled();

    expect(
      saved.networks.value.values.map((network) => network.networkName),
      contains('imported'),
    );
    expect(messages, isEmpty);
  });

  test(
    'an unsupported imported cipher leaves the saved networks intact',
    () async {
      final store = await seedWith({'n1': Network()..networkName = 'alpha'});
      final before = await store.file.readAsString();
      final messages = <String>[];
      final controller = build(
        backend: FakeBackend(),
        messages: messages,
        pickConfig: () async => const PickedConfig(
          name: 'cipher.toml',
          content:
              '[network_identity]\nnetwork_name = "imported"\n'
              '[flags]\nencryption_algorithm = "unknown"\n',
        ),
        validateConfig: (_) {},
      );
      addTearDown(controller.dispose);

      await controller.importFromFile();
      await saved.settled();

      expect(saved.networks.value.keys, ['n1']);
      expect(await store.file.readAsString(), before);
      expect(messages.single, contains('cipher.toml'));
      expect(messages.single, contains('Unsupported encryption_algorithm'));
    },
  );

  test('rejects a config EasyTier or the name rule refuses', () async {
    await seedNetworks();
    final messages = <String>[];
    const content = '[network_identity]\nnetwork_name = "alpha"\n';
    final rejected = build(
      backend: FakeBackend(),
      messages: messages,
      pickConfig: () async =>
          const PickedConfig(name: 'taken.toml', content: content),
      validateConfig: (_) {},
    );
    addTearDown(rejected.dispose);

    await rejected.importFromFile();

    expect(messages, [
      strings.controllerImportInvalid(
        'taken.toml',
        strings.validationNetworkExists,
      ),
    ]);

    messages.clear();
    final invalid = build(
      backend: FakeBackend(),
      messages: messages,
      pickConfig: () async =>
          const PickedConfig(name: 'broken.toml', content: content),
      validateConfig: (_) => throw const FormatException('bad toml'),
    );
    addTearDown(invalid.dispose);

    await invalid.importFromFile();

    expect(messages.single, contains('broken.toml'));
    expect(messages.single, contains('FormatException: bad toml'));
  });

  test(
    'an unreadable file, and a dismissed picker, say what happened',
    () async {
      await seedNetworks();
      final messages = <String>[];
      final unreadable = build(
        backend: FakeBackend(),
        messages: messages,
        pickConfig: () async => throw const FileSystemException('gone'),
      );
      addTearDown(unreadable.dispose);
      await unreadable.importFromFile();
      expect(messages, [strings.controllerFileUnavailable]);

      messages.clear();
      final dismissed = build(
        backend: FakeBackend(),
        messages: messages,
        pickConfig: () async => null,
      );
      addTearDown(dismissed.dispose);
      await dismissed.importFromFile();
      expect(messages, isEmpty);
    },
  );

  test('exports a network as its raw EasyTier TOML', () async {
    await seedNetworks();
    final messages = <String>[];
    final writes = <(String, String)>[];
    final controller = build(
      backend: FakeBackend(),
      messages: messages,
      saveExportFile: (name, content) async {
        writes.add((name, content));
        return true;
      },
    );
    addTearDown(controller.dispose);

    await controller.exportConfig('n1');

    final (name, content) = writes.single;
    expect(name, 'alpha.toml');
    expect(content, (await persisted('n1')).toEasyTierToml());
    expect(messages, [strings.controllerExported]);
  });

  test('a cancelled export is silent, a failed one is reported', () async {
    await seedNetworks();
    final messages = <String>[];
    final cancelled = build(
      backend: FakeBackend(),
      messages: messages,
      saveExportFile: (_, _) async => false,
    );
    addTearDown(cancelled.dispose);
    await cancelled.exportConfig('n1');
    expect(messages, isEmpty);

    final failing = build(
      backend: FakeBackend(),
      messages: messages,
      saveExportFile: (_, _) async => throw StateError('disk full'),
    );
    addTearDown(failing.dispose);
    await failing.exportConfig('n1');
    expect(messages.single, startsWith('Failed to export config:'));
  });

  test('an export suggests a file name every platform accepts', () {
    expect(exportFileName('home:1/2'), 'home_1_2.toml');
  });

  test('keeps no periodic polling timer even while instances run', () async {
    await seedNetworks();
    final backend = CountingBackend();
    final controller = build(backend: backend, messages: <String>[]);
    addTearDown(controller.dispose);

    controller.setActive(true);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(backend.collects, 1);

    await controller.toggle('n1', true);
    final settled = backend.collects;
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(backend.collects, settled);

    controller.setActive(false);
    expect(controller.active, isFalse);
  });

  test('refreshes when backend status recovers to ready', () async {
    await seedNetworks();
    final backend = _StatusCountingBackend();
    final controller = build(backend: backend, messages: <String>[]);
    addTearDown(controller.dispose);

    controller.setActive(true);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(backend.collects, 1);

    backend.statusSignal.value = BackendStatus.unavailable;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(backend.collects, 1);

    backend.statusSignal.value = BackendStatus.ready;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(backend.collects, 2);
  });

  // Nothing may write a signal once the controller is gone: each case leaves
  // its action in flight, disposes mid-await, and releases it afterwards.

  test('disposing during a refresh writes no disposed signal', () async {
    await seedNetworks();
    final backend = _GatedCollectBackend(fail: true);
    final controller = build(backend: backend, messages: <String>[]);

    final refreshing = controller.refresh();
    expect(controller.refreshing.value, isTrue);
    controller.dispose();
    backend.gate.complete();

    await expectLater(refreshing, completes);
    expect(controller.refreshing.peek(), isTrue, reason: 'the guard release');
    expect(controller.refreshError.peek(), isNull, reason: 'the error report');
    expect(
      instances.disposed,
      isFalse,
      reason: 'the shared store outlives the controller',
    );
  });

  test('disposing during a delete writes no disposed signal', () async {
    await seedNetworks();
    final confirm = Completer<bool>();
    final controller = build(
      backend: FakeBackend(),
      messages: <String>[],
      confirmDelete: (_) => confirm.future,
    );

    final deleting = controller.delete('n1');
    expect(controller.deleting.value, {'n1'});
    controller.dispose();
    confirm.complete(true);

    await expectLater(deleting, completes);
    expect(saved.networks.value.keys, ['n2'], reason: 'the delete still lands');
    expect(controller.deleting.peek(), {'n1'}, reason: 'the finally');
    expect(controller.transitions.peek(), isEmpty);
  });

  test('disposing during a batch delete writes no disposed signal', () async {
    await seedNetworks();
    final messages = <String>[];
    final controller = build(backend: FakeBackend(), messages: messages);
    await controller.refresh();
    controller.selection
      ..enter()
      ..select(['n1', 'n2']);

    final deleting = controller.deleteSelection();
    controller.dispose();

    // The batch still lands, and the disposed selection is never written.
    await expectLater(deleting, completes);
    expect(saved.networks.value, isEmpty);
    expect(messages, isEmpty);
    expect(
      controller.selection.selecting.peek(),
      isTrue,
      reason: 'nothing exits a selection the page no longer owns',
    );
  });

  test('disposing during a start writes no disposed signal', () async {
    await seedNetworks();
    final backend = _GatedStartBackend();
    final controller = build(backend: backend, messages: <String>[]);
    await controller.refresh();

    final starting = controller.toggle('n1', true);
    await backend.entered.future;
    expect(controller.transitions.value['n1'], NetworkTransition.starting);
    controller.dispose();
    backend.gate.complete();

    await expectLater(starting, completes);
    expect(
      controller.transitions.peek()['n1'],
      NetworkTransition.starting,
      reason: 'the failed marker is not written after dispose',
    );
    expect(backend.started, isEmpty);
  });

  test('disposing during a stop writes no disposed signal', () async {
    await seedNetworks();
    final backend = _GatedStopBackend();
    final controller = build(backend: backend, messages: <String>[]);
    await controller.refresh();

    final stopping = controller.toggle('n1', false);
    await backend.entered.future;
    expect(controller.transitions.value['n1'], NetworkTransition.stopping);
    controller.dispose();
    backend.gate.complete();

    await expectLater(stopping, completes);
    expect(
      controller.transitions.peek()['n1'],
      NetworkTransition.stopping,
      reason: 'the removal is not written after dispose',
    );
  });

  test(
    'disposing while the discard dialog is open writes no selection',
    () async {
      await seedNetworks();
      final gate = Completer<void>();
      final controller = build(
        backend: FakeBackend(),
        messages: <String>[],
        invalidInput: () => true,
        confirmDiscardDialog: () async {
          await gate.future;
          return true;
        },
      );
      controller.start();
      expect(controller.selectedId.value, 'n1');

      // The selection is parked in the page's modal dialog when the page goes.
      final selecting = controller.select('n2');
      controller.dispose();
      gate.complete();

      await expectLater(selecting, completes);
      expect(
        controller.selectedId.peek(),
        'n1',
        reason: 'the late selection is dropped',
      );
    },
  );

  test(
    'disposing while the discard dialog is open leaves the tab alone',
    () async {
      await seedNetworks();
      final gate = Completer<void>();
      final controller = build(
        backend: FakeBackend(
          collected: () => {
            'alpha': {'running': true},
            'beta': {'running': true},
          },
        ),
        messages: <String>[],
        isWide: () => true,
        invalidInput: () => true,
        confirmDiscardDialog: () async {
          await gate.future;
          return true;
        },
      );
      controller.start();
      await controller.refresh();
      expect(controller.selectedId.value, 'n1');

      final logging = controller.log('n2');
      controller.dispose();
      gate.complete();

      await expectLater(logging, completes);
      expect(controller.selectedId.peek(), 'n1');
      expect(
        controller.instanceTab.peek(),
        InstanceTab.peers,
        reason: 'the late tab switch is dropped',
      );
    },
  );

  test('disposing while the save dialog is open writes no message', () async {
    await seedNetworks();
    final messages = <String>[];
    final gate = Completer<bool>();
    final controller = build(
      backend: FakeBackend(),
      messages: messages,
      saveExportFile: (_, _) => gate.future,
    );

    final exporting = controller.exportConfig('n1');
    controller.dispose();
    gate.complete(true);

    await expectLater(exporting, completes);
    expect(messages, isEmpty, reason: 'the page that would show it is gone');
  });

  group('drag and drop config import', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('yukari_drop_ctrl_');
    });

    tearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    File writeToml(String name, String content) =>
        File(p.join(tempDir.path, name))..writeAsStringSync(content);

    test(
      'setDraggingConfig updates state and ignores disposed calls',
      () async {
        await seedNetworks();
        final controller = build(backend: FakeBackend(), messages: <String>[]);

        expect(controller.draggingConfig.value, isFalse);
        controller.setDraggingConfig(true);
        expect(controller.draggingConfig.value, isTrue);
        controller.setDraggingConfig(false);
        expect(controller.draggingConfig.value, isFalse);

        controller.dispose();
        controller.setDraggingConfig(true);
        expect(controller.draggingConfig.peek(), isFalse);
      },
    );

    test(
      'imports a single dropped .toml file silently and clears drag',
      () async {
        await seedNetworks();
        final messages = <String>[];
        final controller = build(
          backend: FakeBackend(),
          messages: messages,
          validateConfig: (_) {},
        );
        addTearDown(controller.dispose);
        final file = writeToml(
          'dropped.TOML',
          '[network_identity]\nnetwork_name = "dropped"\n',
        );

        controller.setDraggingConfig(true);
        await controller.importDroppedFiles([file.path]);
        await saved.settled();

        expect(controller.draggingConfig.value, isFalse);
        expect(
          saved.networks.value.values.map((network) => network.networkName),
          contains('dropped'),
        );
        expect(messages, isEmpty);
      },
    );

    test(
      'reports empty drop, non-toml, missing, oversized, and bad UTF-8',
      () async {
        await seedNetworks();
        final messages = <String>[];
        final controller = build(
          backend: FakeBackend(),
          messages: messages,
          validateConfig: (_) {},
        );
        addTearDown(controller.dispose);

        await controller.importDroppedFiles(const []);
        expect(messages.single, strings.controllerImportDropTomlOnly);

        messages.clear();
        await controller.importDroppedFiles(const [
          'hello',
          'https://example.com/alpha.toml',
        ]);
        expect(messages.single, strings.controllerImportDropTomlOnly);

        messages.clear();
        final txt = writeToml('notes.txt', 'hello');
        await controller.importDroppedFiles([txt.path]);
        expect(messages.single, strings.controllerImportNotToml('notes.txt'));

        messages.clear();
        final dir = Directory(p.join(tempDir.path, 'dir.toml'))..createSync();
        await controller.importDroppedFiles([dir.path]);
        expect(messages.single, strings.controllerFileUnavailable);

        messages.clear();
        await controller.importDroppedFiles([
          p.join(tempDir.path, 'missing.toml'),
        ]);
        expect(messages.single, strings.controllerFileUnavailable);

        messages.clear();
        final huge = File(p.join(tempDir.path, 'huge.toml'))
          ..writeAsBytesSync(List<int>.filled(maxImportedConfigBytes + 1, 65));
        await controller.importDroppedFiles([huge.path]);
        expect(messages.single, contains('huge.toml'));

        messages.clear();
        final badUtf8 = File(p.join(tempDir.path, 'bad_utf8.toml'))
          ..writeAsBytesSync(const [0xFF, 0xFE, 0xFD]);
        await controller.importDroppedFiles([badUtf8.path]);
        expect(messages.single, contains('bad_utf8.toml'));
      },
    );

    test('rejects invalid dropped config and duplicate name', () async {
      await seedNetworks();
      final messages = <String>[];
      final duplicate = writeToml(
        'taken.toml',
        '[network_identity]\nnetwork_name = "alpha"\n',
      );
      final rejected = build(
        backend: FakeBackend(),
        messages: messages,
        validateConfig: (_) {},
      );
      addTearDown(rejected.dispose);

      await rejected.importDroppedFiles([duplicate.path]);
      expect(messages, [
        strings.controllerImportInvalid(
          'taken.toml',
          strings.validationNetworkExists,
        ),
      ]);

      messages.clear();
      final broken = build(
        backend: FakeBackend(),
        messages: messages,
        validateConfig: (_) => throw const FormatException('bad toml'),
      );
      addTearDown(broken.dispose);
      await broken.importDroppedFiles([duplicate.path]);
      expect(messages.single, contains('taken.toml'));
      expect(messages.single, contains('FormatException: bad toml'));
    });

    test('batch drop reports all success, partial, and all failed', () async {
      await seedNetworks();
      final messages = <String>[];
      final controller = build(
        backend: FakeBackend(),
        messages: messages,
        validateConfig: (_) {},
      );
      addTearDown(controller.dispose);

      final one = writeToml(
        'one.toml',
        '[network_identity]\nnetwork_name = "gamma"\n',
      );
      final two = writeToml(
        'two.toml',
        '[network_identity]\nnetwork_name = "delta"\n',
      );
      await controller.importDroppedFiles([one.path, two.path]);
      await saved.settled();
      expect(messages, [strings.controllerImportBatchSuccess(2)]);
      expect(
        saved.networks.value.values.map((network) => network.networkName),
        containsAll(['gamma', 'delta']),
      );

      messages.clear();
      final three = writeToml(
        'three.toml',
        '[network_identity]\nnetwork_name = "epsilon"\n',
      );
      final dup = writeToml(
        'dup.toml',
        '[network_identity]\nnetwork_name = "epsilon"\n',
      );
      final notToml = writeToml('skip.txt', 'ignored');
      await controller.importDroppedFiles([three.path, dup.path, notToml.path]);
      await saved.settled();
      expect(messages, [strings.controllerImportBatchPartial(1, 2)]);

      messages.clear();
      await controller.importDroppedFiles([dup.path, notToml.path]);
      expect(messages, [strings.controllerImportBatchFailed(2)]);
    });

    test('disposing during dropped import writes no message', () async {
      await seedNetworks();
      final messages = <String>[];
      final controller = build(
        backend: FakeBackend(),
        messages: messages,
        validateConfig: (_) {},
      );
      final one = writeToml(
        'late_one.toml',
        '[network_identity]\nnetwork_name = "late_one"\n',
      );
      final two = writeToml(
        'late_two.toml',
        '[network_identity]\nnetwork_name = "late_two"\n',
      );

      final importing = controller.importDroppedFiles([one.path, two.path]);
      controller.dispose();
      await expectLater(importing, completes);
      expect(messages, isEmpty);
    });

    test('concurrent drops with duplicate network name save only one', () async {
      await seedNetworks();
      final messages = <String>[];
      final controller = build(
        backend: FakeBackend(),
        messages: messages,
        validateConfig: (_) {},
      );
      addTearDown(controller.dispose);
      final first = writeToml(
        'first.toml',
        '[network_identity]\nnetwork_name = "shared_name"\n',
      );
      final second = writeToml(
        'second.toml',
        '[network_identity]\nnetwork_name = "shared_name"\n',
      );

      await Future.wait([
        controller.importDroppedFiles([first.path]),
        controller.importDroppedFiles([second.path]),
      ]);
      await saved.settled();

      expect(
        saved.networks.value.values
            .where((network) => network.networkName == 'shared_name')
            .length,
        1,
      );
      // Both files are read concurrently, so either may reach the queue first.
      expect(messages, hasLength(1));
      expect(
        messages.single,
        anyOf(
          strings.controllerImportInvalid(
            'first.toml',
            strings.validationNetworkExists,
          ),
          strings.controllerImportInvalid(
            'second.toml',
            strings.validationNetworkExists,
          ),
        ),
      );
    });

    test('importFromFile reports oversized picked file with details', () async {
      await seedNetworks();
      final messages = <String>[];
      final controller = build(
        backend: FakeBackend(),
        messages: messages,
        pickConfig: () async =>
            throw const FileTooLargeException('huge.toml', 1024),
      );
      addTearDown(controller.dispose);

      await controller.importFromFile();

      expect(messages.single, contains('huge.toml'));
      expect(messages.single, contains('1 KiB'));
    });
  });

  test(
    'a refresh interrupted by leaving foreground sets no stale refreshError',
    () async {
      await seedNetworks();
      final backend = _GatedCollectBackend(fail: true);
      final controller = build(backend: backend, messages: <String>[]);
      addTearDown(controller.dispose);

      controller.setActive(true);
      await pumpEventQueue();
      expect(controller.refreshing.value, isTrue);

      controller.setActive(false);
      backend.gate.complete();
      await pumpEventQueue();

      expect(controller.refreshing.value, isFalse);
      expect(controller.refreshError.value, isNull);
    },
  );
}

/// A backend whose collection waits for the test, then can fail.
class _GatedCollectBackend extends FakeBackend {
  _GatedCollectBackend({this.fail = false});

  final gate = Completer<void>();
  final bool fail;

  @override
  Future<Map<String, Map<String, Object?>>> collectInfos() async {
    await gate.future;
    if (fail) throw Exception('boom');
    return super.collectInfos();
  }
}

/// A backend whose status signal can be toggled in tests.
class _StatusCountingBackend extends CountingBackend {
  final Signal<BackendStatus> statusSignal = signal(BackendStatus.ready);

  @override
  ReadonlySignal<BackendStatus> get status => statusSignal;
}

/// A backend whose first start waits for the test, then fails.
class _GatedStartBackend extends FakeBackend {
  final gate = Completer<void>();
  final entered = Completer<void>();

  @override
  Future<void> start(String id, Network network) async {
    entered.complete();
    await gate.future;
    throw Exception('no tun');
  }
}

/// A backend that reports one running instance and whose stop waits for the
/// test, then fails.
class _GatedStopBackend extends FakeBackend {
  _GatedStopBackend()
    : super(
        collected: () => {
          'n1': {'running': true},
        },
      );

  final gate = Completer<void>();
  final entered = Completer<void>();

  @override
  Future<void> stop(List<String> ids) async {
    entered.complete();
    await gate.future;
    throw Exception('stuck');
  }
}

/// A backend whose first start fails and whose second succeeds.
class _FlakyStartBackend extends FakeBackend {
  int starts = 0;

  @override
  Future<void> start(String id, Network network) async {
    starts++;
    if (starts == 1) throw Exception('no tun');
    return super.start(id, network);
  }
}
