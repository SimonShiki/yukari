import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals.dart';
import 'package:yukari/backend/android_apps.dart';
import 'package:yukari/controllers/settings/app_proxy_controller.dart';
import 'package:yukari/l10n/l10n.dart';
import 'package:yukari/models/installed_app.dart';
import 'package:yukari/pages/settings/app_proxy_page.dart';
import 'package:yukari/pages/settings/widgets/app_proxy_list_item.dart';
import 'package:yukari/signals/app_proxy.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/models.dart';

import '../fake_backend.dart';

class _FakeInstalledAppsSource implements InstalledAppsSource {
  _FakeInstalledAppsSource(this.apps);

  final List<InstalledApp> apps;

  @override
  Future<List<InstalledApp>> listApps() async => apps;

  @override
  Uint8List? cachedIcon(String packageName) => null;

  @override
  Future<Uint8List?> loadIcon(String packageName) async => null;
}

class _ServiceFakeBackend extends FakeBackend {
  final applied = <AppProxyConfig>[];

  @override
  BackendKind get kind => BackendKind.service;

  @override
  Future<void> applyAppProxy(AppProxyConfig config) async {
    applied.add(config);
  }
}

void main() {
  final sampleApps = [
    const InstalledApp(
      packageName: 'com.zeta.chat',
      name: 'Zeta Chat',
      isSystem: false,
      installedAt: 200,
      updatedAt: 500,
    ),
    const InstalledApp(
      packageName: 'com.alpha.browser',
      name: 'Alpha Browser',
      isSystem: false,
      installedAt: 100,
      updatedAt: 900,
    ),
    const InstalledApp(
      packageName: 'com.android.systemui',
      name: 'System UI',
      isSystem: true,
      installedAt: 50,
      updatedAt: 50,
    ),
  ];

  Future<AppProxyController> pumpPicker(
    WidgetTester tester, {
    required NetworkBackend backend,
    required Map<String, Instance> running,
  }) async {
    final controller = AppProxyController(
      appsSource: _FakeInstalledAppsSource(sampleApps),
      backend: signal(backend),
      runningInstances: signal(running),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: AppProxyPage(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets(
    'renders apps, filters system apps, searches, sorts, and toggles allow/deny icons',
    (tester) async {
      await initAppProxy(null);
      addTearDown(() => initAppProxy(null));
      final serviceBackend = _ServiceFakeBackend();
      await updateAppProxy(
        const AppProxyConfig(mode: AppProxyMode.allow),
        activeBackend: serviceBackend,
        hasRunningNetworks: false,
      );

      await pumpPicker(tester, backend: serviceBackend, running: const {});

      expect(find.byIcon(Icons.sort_rounded), findsOneWidget);
      expect(find.byIcon(Icons.more_vert_rounded), findsOneWidget);
      expect(
        tester.widget<M3ESegmentedList>(find.byType(M3ESegmentedList)).margin,
        EdgeInsets.zero,
      );

      // User apps only by default: System UI is hidden.
      expect(find.text('Alpha Browser'), findsOneWidget);
      expect(find.text('com.alpha.browser'), findsOneWidget);
      expect(find.text('Zeta Chat'), findsOneWidget);
      expect(find.text('System UI'), findsNothing);

      // Default sort is Name ascending: Alpha Browser appears above Zeta Chat.
      expect(
        tester.getTopLeft(find.text('Alpha Browser')).dy,
        lessThan(tester.getTopLeft(find.text('Zeta Chat')).dy),
      );

      // Filter -> Include system apps.
      await tester.tap(find.byTooltip('Filter apps'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Include system apps'));
      await tester.pumpAndSettle();
      expect(find.text('System UI'), findsOneWidget);

      // Sort -> Descending.
      await tester.tap(find.byTooltip('Sort apps'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descending'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Zeta Chat')).dy,
        lessThan(tester.getTopLeft(find.text('Alpha Browser')).dy),
      );

      // Sort -> Update date ascending (System UI=50, Zeta=500, Alpha=900).
      await tester.tap(find.byTooltip('Sort apps'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update date'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Sort apps'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ascending'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('System UI')).dy,
        lessThan(tester.getTopLeft(find.text('Zeta Chat')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Zeta Chat')).dy,
        lessThan(tester.getTopLeft(find.text('Alpha Browser')).dy),
      );

      // Search filters by name/package.
      await tester.enterText(find.byType(SearchBar), 'zeta');
      await tester.pumpAndSettle();
      expect(find.text('Zeta Chat'), findsOneWidget);
      expect(find.text('Alpha Browser'), findsNothing);

      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('Alpha Browser'), findsOneWidget);

      // Allow mode shows checkmark icon on selected app and applies immediately in service mode.
      await tester.tap(find.text('Alpha Browser'));
      await tester.pumpAndSettle();
      final allowIcon = find.descendant(
        of: find.widgetWithText(AppProxyListItem, 'Alpha Browser'),
        matching: find.byIcon(Icons.check_circle_rounded),
      );
      expect(allowIcon, findsOneWidget);
      final allowScheme = Theme.of(tester.element(allowIcon)).colorScheme;
      expect(
        tester.widget<Icon>(allowIcon).color,
        allowScheme.onSecondaryContainer,
      );
      expect(serviceBackend.applied.last.allowPackages, ['com.alpha.browser']);
    },
  );

  testWidgets(
    'Deny mode shows block icon and App mode with running network shows restart toolbar',
    (tester) async {
      await initAppProxy(null);
      addTearDown(() => initAppProxy(null));
      final appBackend = FakeBackend();
      await updateAppProxy(
        const AppProxyConfig(mode: AppProxyMode.deny),
        activeBackend: appBackend,
        hasRunningNetworks: false,
      );

      await pumpPicker(
        tester,
        backend: appBackend,
        running: {
          'n1': Instance(
            network: Network()..networkName = 'alpha',
            status: InstanceStatus.running,
            myself: null,
            peers: const [],
            events: const [],
          ),
        },
      );

      await tester.tap(find.text('Zeta Chat'));
      await tester.pumpAndSettle();
      final denyIcon = find.descendant(
        of: find.widgetWithText(AppProxyListItem, 'Zeta Chat'),
        matching: find.byIcon(Icons.block_rounded),
      );
      expect(denyIcon, findsOneWidget);
      final denyScheme = Theme.of(tester.element(denyIcon)).colorScheme;
      expect(tester.widget<Icon>(denyIcon).color, denyScheme.onErrorContainer);
      expect(find.byType(M3EHorizontalFloatingToolbar), findsOneWidget);
      expect(find.text('Restart to apply'), findsOneWidget);
      expect(
        find.byTooltip('Restart the VPN to apply changes'),
        findsOneWidget,
      );

      await tester.tap(find.text('Save and Restart'));
      await tester.pumpAndSettle();
      expect(find.byType(M3EHorizontalFloatingToolbar), findsNothing);
      expect(savedAppProxyConfig.value.denyPackages, ['com.zeta.chat']);
    },
  );

  testWidgets(
    'floating restart toolbar fits narrow phone width without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await initAppProxy(null);
      addTearDown(() => initAppProxy(null));
      final appBackend = FakeBackend();
      await updateAppProxy(
        const AppProxyConfig(mode: AppProxyMode.allow),
        activeBackend: appBackend,
        hasRunningNetworks: false,
      );

      await pumpPicker(
        tester,
        backend: appBackend,
        running: {
          'n1': Instance(
            network: Network()..networkName = 'alpha',
            status: InstanceStatus.running,
            myself: null,
            peers: const [],
            events: const [],
          ),
        },
      );

      await tester.tap(find.text('Alpha Browser'));
      await tester.pumpAndSettle();
      expect(find.byType(M3EHorizontalFloatingToolbar), findsOneWidget);
      expect(find.text('Restart to apply'), findsOneWidget);
      expect(find.text('Discard'), findsOneWidget);
      expect(find.text('Save and Restart'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'typing keeps clear button stable and showRestartBar skips rebuilding M3ESegmentedList',
    (tester) async {
      await initAppProxy(null);
      addTearDown(() => initAppProxy(null));
      final appBackend = FakeBackend();
      await updateAppProxy(
        const AppProxyConfig(mode: AppProxyMode.allow),
        activeBackend: appBackend,
        hasRunningNetworks: false,
      );
      final running = signal<Map<String, Instance>>(const {});
      final controller = AppProxyController(
        appsSource: _FakeInstalledAppsSource(sampleApps),
        backend: signal(appBackend),
        runningInstances: running,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: AppProxyPage(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      controller.setQuery('a');
      await tester.pump();
      final clearFinder = find.ancestor(
        of: find.byTooltip('Clear search'),
        matching: find.byType(IconButton),
      );
      final clearBefore = tester.widget<IconButton>(clearFinder);
      controller.setQuery('al');
      await tester.pump();
      expect(
        identical(tester.widget<IconButton>(clearFinder), clearBefore),
        isTrue,
      );

      // Stage a pending change with a running network, then flip running off.
      final runningInstance = Instance(
        network: Network()..networkName = 'alpha',
        status: InstanceStatus.running,
        myself: null,
        peers: const [],
        events: const [],
      );
      running.value = {'n1': runningInstance};
      await tester.tap(find.text('Alpha Browser'));
      await tester.pumpAndSettle();
      expect(controller.showRestartBar.peek(), isTrue);
      final listBefore = tester.widget<M3ESegmentedList>(
        find.byType(M3ESegmentedList),
      );

      running.value = const {};
      await tester.pump();
      expect(controller.showRestartBar.peek(), isFalse);
      expect(
        identical(
          tester.widget<M3ESegmentedList>(find.byType(M3ESegmentedList)),
          listBefore,
        ),
        isTrue,
      );
    },
  );
}
