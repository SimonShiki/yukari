import 'dart:io';
import 'dart:ui' show Brightness;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:signals/signals.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/log_entry.dart';
import 'package:yukari/controllers/networks/network_page_controller.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari/signals/instance_logs.dart';
import 'package:yukari/signals/instances.dart' as running;
import 'package:yukari/signals/networks.dart' as saved;
import 'package:yukari/signals/settings.dart';
import 'package:yukari/system/tray_controller.dart';
import 'package:yukari/system/tray_menu.dart';

import '../async_support.dart';
import '../fake_autostart.dart';
import '../fake_backend.dart';
import '../fake_tray_platform.dart';
import '../networks_fixture.dart';
import 'instance_info.dart';
import 'service_like_backend.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await initSettings(autostart: FakeAutostart());
    await seedNetworks();
  });

  TrayController controller(
    FakeTrayPlatform platform, {
    NetworkBackend? backend,
  }) {
    final backendSignal = signal<NetworkBackend>(backend ?? FakeBackend());
    final created = TrayController(platform: platform, backend: backendSignal);
    addTearDown(() {
      created.dispose();
      backendSignal.dispose();
    });
    return created;
  }

  /// The main window's networks list controller, reading the same stores.
  NetworkPageController pageController(NetworkBackend backend) {
    final created = NetworkPageController(
      backend: backend,
      navigate: (route, id) {},
      showMessage: (message) {},
      confirmDelete: (network) async => false,
      showTunPermissionWarning: (network) async {},
    );
    addTearDown(created.dispose);
    // The main window is visible: its controller keeps collecting while it is.
    created.setActive(true);
    return created;
  }

  bool cardRunning(NetworkPageController page, String id) =>
      page.cards.value.firstWhere((card) => card.id == id).running;

  /// Waits for [condition], giving the service-like backend's multi-millisecond
  /// calls real time to settle; [waitFor]'s zero-delay turns do not wait long
  /// enough for them.
  Future<void> eventually(bool Function() condition) async {
    for (var turn = 0; turn < 200; turn++) {
      if (condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(condition(), isTrue);
  }

  test('starts the tray with the theme icon and the localized menu', () async {
    final platform = FakeTrayPlatform();
    await controller(platform).start();
    await pumpEventQueue();

    expect(platform.initializeCalls, 1);
    expect(
      settings.behavior.trayAvailable.value,
      isTrue,
      reason: 'the settings row may offer to hide the window in this tray',
    );
    expect(platform.visible, isTrue);
    expect(platform.closeInterceptor, isNotNull);
    expect(platform.icons, hasLength(1));
    expect(platform.icons.single, isNotEmpty);
    expect(_itemIds(platform.menu!), [
      'open',
      'networks',
      'network:n1',
      'network:n2',
      'exit',
    ], reason: 'networks are a flat section, not a submenu');
    expect(platform.item('network:n1')!.label, contains('alpha'));
    expect(platform.item('network:n2')!.label, contains('beta'));
    expect(
      platform.item('networks')!.enabled,
      isFalse,
      reason: 'the section label is not clickable',
    );
    expect(platform.item('network:n1'), isNotNull);
  });

  test('keeps closing the app when the session has no tray icon', () async {
    final platform = FakeTrayPlatform()..available = false;
    final tray = controller(platform);
    await tray.start();
    await pumpEventQueue();

    expect(platform.initializeCalls, 1);
    expect(settings.behavior.trayAvailable.value, isFalse);
    expect(platform.closeWindow(), isFalse);
    expect(platform.hideWindowCalls, 0);
    expect(
      platform.notices,
      isEmpty,
      reason: 'no notice about a tray that is not there',
    );
    expect(platform.visible, isNull);
    expect(platform.icons, isEmpty);
  });

  test('draws the dark-panel icon when the platform turns dark', () async {
    final platform = FakeTrayPlatform();
    final tray = controller(platform);
    await tray.start();
    await pumpEventQueue();
    final lightIcon = platform.icons.single;
    platform.icons.clear();

    tray.setBrightness(Brightness.dark);
    expect(platform.icons, hasLength(1));
    expect(platform.icons.single, isNot(lightIcon));

    tray.setBrightness(Brightness.dark);
    expect(
      platform.icons,
      hasLength(1),
      reason: 'the same theme is not redrawn',
    );

    tray.setBrightness(Brightness.light);
    expect(platform.icons.last, lightIcon);
  });

  test('labels a running network with peers, its own IP and traffic', () async {
    var received = 0;
    final backend = FakeBackend(
      collected: () => {
        'n1': instanceInfo(peers: [instancePeer(rx: received, tx: 0)]),
      },
    );
    final platform = FakeTrayPlatform();
    final tray = controller(platform, backend: backend);
    await tray.start();
    await pumpEventQueue();

    expect(platform.item('network:n1')!.checked, isTrue);
    expect(platform.item('network:n2')!.checked, isFalse);
    expect(
      platform.item('network:n1')!.label,
      allOf(contains('alpha'), contains('2')),
      reason: 'one reported peer and this device; the first sample has no rate',
    );

    await Future<void>.delayed(const Duration(milliseconds: 20));
    received = 2048;
    await running.refreshInstances(backend);
    await pumpEventQueue();

    final label = platform.item('network:n1')!.label;
    expect(
      label,
      allOf(contains('alpha'), contains('2')),
      reason: 'the count is kept in place',
    );
    expect(
      platform.item('network:n2')!.label,
      contains('beta'),
      reason: 'a stopped network has no details',
    );
  });

  test('counts this device in a lone running network', () async {
    final backend = FakeBackend(collected: () => {'n1': instanceInfo()});
    final platform = FakeTrayPlatform();
    await controller(platform, backend: backend).start();
    await pumpEventQueue();

    expect(
      platform.item('network:n1')!.label,
      allOf(contains('alpha'), contains('1')),
    );
  });

  test('shows a disabled row when no network is saved', () async {
    await seedWith({});
    final platform = FakeTrayPlatform();
    await controller(platform).start();
    await pumpEventQueue();

    expect(_itemIds(platform.menu!), [
      'open',
      'networks',
      'no-networks',
      'exit',
    ]);
    expect(platform.item('no-networks')!.enabled, isFalse);
  });

  test('opens the window instead of starting without TUN access', () async {
    final backend = FakeBackend()..access = TunAccess.elevationRequired;
    final platform = FakeTrayPlatform();
    final tray = controller(platform, backend: backend);
    await tray.start();
    await pumpEventQueue();

    platform.item('network:n1')!.onSelected!();
    await waitFor(() => platform.showWindowCalls == 1);

    expect(
      backend.started,
      isEmpty,
      reason: 'access can only be granted in the window',
    );
    expect(platform.item('network:n1')!.checked, isFalse);
  });

  test("a tray start clears the previous run's event log", () async {
    final backend = FakeBackend();
    final platform = FakeTrayPlatform();
    final tray = controller(platform, backend: backend);
    await tray.start();
    await pumpEventQueue();
    seedInstanceLogs('n1', [LogEntry.parse('an event from the previous run')]);
    expect(instanceLogs('n1').value, isNotEmpty);

    platform.item('network:n1')!.onSelected!();
    await waitFor(() => backend.started.containsKey('n1'));

    expect(
      instanceLogs('n1').value,
      isEmpty,
      reason: 'a new run starts with a clean log, as from the page',
    );
  });

  test(
    'mirrors the page list in service mode, before and after actions',
    () async {
      final backend = ServiceLikeBackend();
      final platform = FakeTrayPlatform();
      final tray = controller(platform, backend: backend);
      final page = pageController(backend);
      await tray.start();
      await pumpEventQueue();

      expect(platform.item('network:n1')!.checked, cardRunning(page, 'n1'));
      expect(platform.item('network:n2')!.checked, cardRunning(page, 'n2'));

      // The tray's action lands in the shared store, so the page's cards agree.
      platform.item('network:n1')!.onSelected!();
      await eventually(() => running.instances.value.containsKey('n1'));
      await pumpEventQueue();
      expect(backend.starts, 1);
      expect(platform.item('network:n1')!.checked, isTrue);
      expect(cardRunning(page, 'n1'), isTrue);
      expect(platform.item('network:n2')!.checked, cardRunning(page, 'n2'));

      // A page action is visible to the tray in the same way.
      await page.toggle('n2', true);
      await eventually(() => running.instances.value.containsKey('n2'));
      await pumpEventQueue();
      expect(platform.item('network:n2')!.checked, isTrue);
      expect(cardRunning(page, 'n2'), isTrue);

      // And stopping works from either side.
      await page.toggle('n1', false);
      await eventually(() => !running.instances.value.containsKey('n1'));
      await pumpEventQueue();
      expect(platform.item('network:n1')!.checked, isFalse);
      expect(cardRunning(page, 'n1'), isFalse);

      platform.item('network:n2')!.onSelected!();
      await eventually(() => !running.instances.value.containsKey('n2'));
      await pumpEventQueue();
      expect(platform.item('network:n2')!.checked, isFalse);
      expect(cardRunning(page, 'n2'), isFalse);
    },
  );

  test('a failed collection does not latch the tray actions', () async {
    final backend = ServiceLikeBackend();
    final platform = FakeTrayPlatform();
    final tray = controller(platform, backend: backend);
    await tray.start();
    await pumpEventQueue();

    // The start lands, but the collection that should report it fails. The old
    // tray-owned page controller latched that error and swallowed every later
    // click, so the menu never caught up.
    backend.collectFailures = 1;
    platform.item('network:n1')!.onSelected!();
    await eventually(() => backend.starts == 1);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(platform.item('network:n1')!.checked, isFalse);

    // The next click sees the store still empty and retries the start; the
    // backend refuses the duplicate, and the successful collection then shows
    // the running network.
    platform.item('network:n1')!.onSelected!();
    await eventually(() => platform.item('network:n1')!.checked == true);
    expect(backend.starts, 2);
  });

  test('the tray starts multiple TUN and no-TUN networks together', () async {
    final tun = Network()..networkName = 'alpha';
    final secondTun = Network()..networkName = 'beta';
    final noTun = (Network()..networkName = 'gamma')..flags.noTun = true;
    await seedWith({'n1': tun, 'n2': secondTun, 'n3': noTun});
    final backend = FakeBackend();
    final platform = FakeTrayPlatform();
    await controller(platform, backend: backend).start();
    await pumpEventQueue();

    backend.started['n1'] = tun;
    await running.refreshInstances(backend);
    await pumpEventQueue();
    expect(platform.item('network:n1')!.checked, isTrue);

    platform.item('network:n2')!.onSelected!();
    await eventually(() => platform.item('network:n2')!.checked == true);
    expect(backend.started.containsKey('n2'), isTrue);

    platform.item('network:n3')!.onSelected!();
    await eventually(() => platform.item('network:n3')!.checked == true);
    expect(backend.started.containsKey('n1'), isTrue);
    expect(backend.started.containsKey('n2'), isTrue);
    expect(backend.started.containsKey('n3'), isTrue);

    platform.item('network:n1')!.onSelected!();
    await eventually(() => platform.item('network:n1')!.checked == false);
    expect(backend.started.containsKey('n1'), isFalse);
  });

  test('opens the window from the menu and quits from it', () async {
    final platform = FakeTrayPlatform();
    await controller(platform).start();
    await pumpEventQueue();

    platform.item('open')!.onSelected!();
    expect(platform.showWindowCalls, 1);

    platform.item('exit')!.onSelected!();
    await waitFor(() => platform.quitCalls == 1);
  });

  test('quitting saves the last accepted edit before exiting', () async {
    final platform = FakeTrayPlatform();
    await controller(platform).start();
    await pumpEventQueue();
    saved.scheduleNetworkEdit(
      'n1',
      saved.networks.peek()['n1']!.copy()..hostname = 'latest',
      onError: (_) {},
    );

    platform.item('exit')!.onSelected!();
    expect(platform.quitCalls, 0);
    await waitFor(() => platform.quitCalls == 1);
    expect((await persisted('n1')).hostname, 'latest');
  });

  test(
    'closing without a tray waits for pending edits before exiting',
    () async {
      final platform = FakeTrayPlatform()..available = false;
      await controller(platform).start();
      saved.scheduleNetworkEdit(
        'n1',
        saved.networks.peek()['n1']!.copy()..hostname = 'latest',
        onError: (_) {},
      );

      expect(platform.closeWindow(), isTrue);
      expect(platform.quitCalls, 0);
      await waitFor(() => platform.quitCalls == 1);
      expect((await persisted('n1')).hostname, 'latest');
    },
  );

  test('a failed edit save keeps the app open and shows its window', () async {
    final store = await seedWith({'n1': Network()..networkName = 'alpha'});
    await store.file.delete();
    await Directory(store.file.path).create();
    final platform = FakeTrayPlatform();
    await controller(platform).start();
    await pumpEventQueue();
    final errors = <Object>[];
    saved.scheduleNetworkEdit(
      'n1',
      saved.networks.peek()['n1']!.copy()..hostname = 'unsaved',
      onError: errors.add,
    );

    platform.item('exit')!.onSelected!();
    await waitFor(() => platform.showWindowCalls == 1);

    expect(platform.quitCalls, 0);
    expect(errors, hasLength(1));
  });

  test('hides the window and notifies once when it is closed', () async {
    final platform = FakeTrayPlatform();
    await controller(platform).start();
    await pumpEventQueue();

    expect(platform.closeWindow(), isTrue);
    await waitFor(() => platform.notices.length == 1);
    expect(platform.hideWindowCalls, 1);
    expect(platform.notices, hasLength(1));
    expect(platform.notices.single.$1, isNotEmpty);
    expect(platform.notices.single.$2, isNotEmpty);

    expect(platform.closeWindow(), isTrue);
    await pumpEventQueue();
    expect(platform.hideWindowCalls, 2);
    expect(platform.notices, hasLength(1), reason: 'it is never repeated');

    // A fresh controller instance remembers the notice across launches.
    final restarted = FakeTrayPlatform();
    await controller(restarted).start();
    await pumpEventQueue();
    expect(restarted.closeWindow(), isTrue);
    await pumpEventQueue();
    expect(restarted.hideWindowCalls, 1);
    expect(restarted.notices, isEmpty);
  });

  test(
    'does not remember the notice when the platform cannot show it',
    () async {
      final platform = FakeTrayPlatform()
        ..notifyError = StateError('no daemon');
      await controller(platform).start();
      await pumpEventQueue();

      expect(platform.closeWindow(), isTrue);
      await waitFor(() => platform.hideWindowCalls == 1);
      await pumpEventQueue();
      expect(platform.notices, isEmpty);

      // A failed notice is tried again by a new controller instance.
      final restarted = FakeTrayPlatform();
      await controller(restarted).start();
      await pumpEventQueue();
      expect(restarted.closeWindow(), isTrue);
      await waitFor(() => restarted.notices.length == 1);
      expect(restarted.notices, hasLength(1));
    },
  );

  test('closes the app when the setting is off', () async {
    final platform = FakeTrayPlatform();
    await controller(platform).start();
    await pumpEventQueue();
    expect(platform.visible, isTrue);

    settings.behavior.setUseSystemTray(false);
    await pumpEventQueue();

    expect(platform.visible, isFalse);
    expect(platform.closeWindow(), isFalse);
    expect(platform.hideWindowCalls, 0);
    expect(platform.notices, isEmpty);
  });

  test('removes and restores the tray when the setting changes', () async {
    final platform = FakeTrayPlatform();
    final tray = controller(platform);
    await tray.start();
    await pumpEventQueue();

    settings.behavior.setUseSystemTray(false);
    await pumpEventQueue();
    expect(platform.visible, isFalse);

    settings.behavior.setUseSystemTray(true);
    await pumpEventQueue();
    expect(platform.visible, isTrue);
    expect(platform.icons, hasLength(2), reason: 'the icon is drawn again');
    final restoredIcon = platform.icons.last;
    tray.setBrightness(Brightness.dark);
    expect(platform.icons.last, isNot(restoredIcon));
  });

  test('disables the network rows while the backend is unavailable', () async {
    final backend = _StatusBackend();
    final platform = FakeTrayPlatform();
    await controller(platform, backend: backend).start();
    await pumpEventQueue();
    expect(platform.item('network:n1')!.enabled, isTrue);

    backend.setStatus(BackendStatus.unavailable);
    await pumpEventQueue();
    expect(platform.item('network:n1')!.enabled, isFalse);

    backend.setStatus(BackendStatus.ready);
    await pumpEventQueue();
    expect(platform.item('network:n1')!.enabled, isTrue);
  });

  test('keeps no periodic timer and reacts to instanceChanges', () async {
    final backend = CountingBackend();
    running.bindInstanceChanges(
      backend,
      debounce: const Duration(milliseconds: 10),
    );
    addTearDown(running.unbindInstanceChanges);
    final platform = FakeTrayPlatform();
    final tray = controller(platform, backend: backend);
    await tray.start();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(backend.collects, 1);

    backend.started['n1'] = saved.networks.value['n1']!;
    await running.refreshInstances(backend);
    final before = backend.collects;
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(
      backend.collects,
      before,
      reason: 'no idle periodic polling timer even while running',
    );

    backend.notifyChange();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(backend.collects, before + 1);
  });
}

/// The IDs of the menu's rows, in order, without separators.
List<String> _itemIds(TrayMenu menu) => [
  for (final entry in menu.entries)
    if (entry is TrayMenuItem) entry.id,
];

/// A backend whose status the test drives.
final class _StatusBackend extends FakeBackend {
  final Signal<BackendStatus> _status = signal(BackendStatus.ready);

  @override
  ReadonlySignal<BackendStatus> get status => _status;

  void setStatus(BackendStatus value) => _status.value = value;
}
