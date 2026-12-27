import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:m3e_core/m3e_core.dart' show M3EButton;
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals.dart';
import 'package:yukari_core/backend/service_version.dart' as service_meta;
import 'package:yukari/controllers/home/home_controller.dart';
import 'package:yukari/l10n/l10n.dart';
import 'package:yukari/signals/backend.dart' as backend_signals;
import 'package:yukari_core/models/backend.dart';
import 'package:yukari_core/models/peer.dart';
import 'package:yukari/pages/home/home_page.dart';
import 'package:yukari/widgets/card_surface/card_surface.dart';
import 'package:yukari/widgets/link_list/link_list.dart';
import 'package:yukari/pages/home/widgets/dashboard_card.dart';
import 'package:yukari/pages/home/widgets/dashboard_skeleton.dart';
import 'package:yukari/signals/networks.dart' as saved;
import 'package:yukari/signals/settings.dart';
import 'package:yukari_core/models/nat_probe.dart';
import 'package:yukari_core/models/runtime_log.dart';

import '../clipboard_support.dart';
import '../fake_backend.dart';
import '../networks_fixture.dart';
import '../system/instance_info.dart';

/// A [FakeBackend] whose reported instances and answer timing the tests
/// control.
class _HomeBackend extends FakeBackend {
  _HomeBackend({this.infos = const {}, this.gate});

  Map<String, Map<String, Object?>> infos;

  /// While set, [collectInfos] waits for it, holding the pre-refresh state.
  Completer<void>? gate;

  @override
  Future<Map<String, Map<String, Object?>>> collectInfos() async {
    final pending = gate;
    if (pending != null) await pending.future;
    return infos;
  }
}

/// A backend that cannot take requests, as when the service is not running.
class _UnreachableBackend extends _HomeBackend {
  final Signal<BackendStatus> _status = signal(BackendStatus.unavailable);

  @override
  ReadonlySignal<BackendStatus> get status => _status;
}

/// A [_HomeBackend] running in service mode.
class _ServiceHomeBackend extends _HomeBackend {
  @override
  BackendKind get kind => BackendKind.service;
}

void main() {
  HomeController controller({
    required FakeBackend backend,
    Future<NatProbe> Function()? probe,
    Future<int?> Function()? probeServiceVersion,
  }) => HomeController(
    backend: backend,
    probe:
        probe ??
        () async => const NatProbe(
          publicAddresses: ['203.0.113.7'],
          natType: NatType.portRestricted,
        ),
    probeServiceVersion: probeServiceVersion ?? () async => null,
  );

  /// Pumps the page behind a router, as the app's shell routes it.
  Future<void> pumpHome(
    WidgetTester tester, {
    required HomeController controller,
    Size size = const Size(1000, 900),
    bool disableAnimations = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp.router(
        localizationsDelegates: const [AppLocalizations.delegate],
        routerConfig: GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) {
                final page = HomePage(controller: controller);
                if (!disableAnimations) return page;
                return MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(disableAnimations: true),
                  child: page,
                );
              },
            ),
            GoRoute(
              path: '/networks',
              builder: (context, state) => const _Route('networks route'),
            ),
            GoRoute(
              path: '/networks/create',
              builder: (context, state) => const _Route('create route'),
            ),
            GoRoute(
              path: '/settings',
              builder: (context, state) => const _Route('settings route'),
            ),
            GoRoute(
              path: '/about',
              builder: (context, state) => const _Route('about route'),
            ),
            GoRoute(
              path: '/settings/runtime-logs',
              builder: (context, state) => const _Route('runtime logs route'),
            ),
          ],
        ),
      ),
    );
  }

  /// The card at [index] in the stat grid.
  Finder cardAt(int index) => find.byType(DashboardCard).at(index);

  /// Settles the first refresh and the cross-fade that replaces the skeleton.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  List<double> cardHeights(WidgetTester tester) => [
    for (var index = 0; index < 4; index++)
      tester.getSize(find.byType(DashboardCard).at(index)).height,
  ];

  testWidgets('shows the header and four skeletons until the first refresh', (
    tester,
  ) async {
    final gate = Completer<void>();
    final answer = Completer<NatProbe>();
    final backend = _HomeBackend(infos: {'n1': instanceInfo()}, gate: gate);
    final home = controller(backend: backend, probe: () => answer.future);
    await tester.runAsync(seedNetworks);
    await pumpHome(tester, controller: home);
    await tester.pump();

    final semantics = tester.ensureSemantics();
    expect(find.text('Running in app mode'), findsOneWidget);
    expect(find.text('IP address'), findsOneWidget);
    expect(find.byType(DashboardSkeleton), findsNWidgets(4));
    final labels = tester
        .widgetList<Semantics>(
          find.descendant(
            of: find.byType(DashboardSkeleton),
            matching: find.byType(Semantics),
          ),
        )
        .map((skeleton) => skeleton.properties.label)
        .toList();
    expect(labels, everyElement('Loading'));
    expect(find.textContaining('of 2 running'), findsNothing);
    final skeletons = cardHeights(tester);
    expect(skeletons.toSet(), hasLength(1));
    semantics.dispose();

    gate.complete();
    answer.complete(const NatProbe());
    await settle(tester);

    expect(find.byType(DashboardSkeleton), findsNothing);
    expect(find.text('1 of 2 running'), findsOneWidget);
    expect(find.text('Virtual IP'), findsOneWidget);
    expect(find.text('10.144.0.2'), findsOneWidget);
    expect(cardHeights(tester), skeletons);
    home.dispose();
  });

  testWidgets('shows the dashboard in one column at 400px', (tester) async {
    final home = controller(
      backend: _HomeBackend(infos: {'n1': instanceInfo(natType: 'Symmetric')}),
    );
    await tester.runAsync(seedNetworks);
    await pumpHome(tester, controller: home, size: const Size(400, 900));
    await settle(tester);

    expect(find.text('Running in app mode'), findsOneWidget);
    expect(find.text('Ready'), findsOneWidget);
    expect(find.text('1 of 2 running'), findsOneWidget);
    expect(find.text('Virtual IP'), findsOneWidget);
    expect(find.text('10.144.0.2'), findsOneWidget);
    expect(find.text('Symmetric'), findsOneWidget);
    expect(find.text('Hard P2P · often relayed'), findsOneWidget);
    expect(find.textContaining('/s'), findsOneWidget);
    expect(find.text('Networks'), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Home'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.byType(Drawer), findsNothing);
    expect(find.text('Settings'), findsNothing);
    expect(find.byTooltip('Detect again'), findsOneWidget);
    expect(cardHeights(tester).toSet(), hasLength(1));
    home.dispose();
  });

  testWidgets('lists every virtual address with a +N more suffix', (
    tester,
  ) async {
    final home = controller(
      backend: _HomeBackend(
        infos: {
          'n1': instanceInfo(virtualIpv4: '10.144.0.2'),
          'n2': instanceInfo(hostname: 'beta', virtualIpv4: '10.144.0.3'),
        },
      ),
    );
    await tester.runAsync(seedNetworks);
    await pumpHome(tester, controller: home, size: const Size(400, 900));
    await settle(tester);

    expect(find.text('2 of 2 running'), findsOneWidget);
    expect(find.text('10.144.0.2'), findsOneWidget);
    expect(find.text('alpha · +1 more'), findsOneWidget);
    expect(find.byTooltip('alpha\nbeta'), findsOneWidget);
    expect(
      find.byTooltip('10.144.0.2  alpha\n10.144.0.3  beta'),
      findsOneWidget,
    );
    home.dispose();
  });

  testWidgets('reveals a truncated card line in full', (tester) async {
    const name = 'a network name far longer than a phone card can show';
    final home = controller(
      backend: _HomeBackend(
        infos: {'n1': instanceInfo(natType: 'SymmetricEasyInc')},
      ),
    );
    await tester.runAsync(() async {
      await seedNetworks();
      final network = saved.networks.value['n1']!;
      network.networkName = name;
      await saved.updateNetwork('n1', network);
    });
    await pumpHome(tester, controller: home, size: const Size(400, 900));
    await settle(tester);

    // The long name is ellipsized in both supporting lines it appears in.
    expect(find.byTooltip(name), findsNWidgets(2));
    // The long NAT label is ellipsized in the value line...
    expect(find.byTooltip('Predictable symmetric'), findsOneWidget);
    // ...as is the compact traffic value, wider than a 400px card.
    expect(find.byTooltip('↓ 0 B/s  ↑ 0 B/s'), findsOneWidget);
    // The selectable address keeps its own long press (copy), not a tooltip.
    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.byTooltip('10.144.0.2'), findsNothing);

    // Long-pressing the truncated supporting line shows the whole string.
    await tester.longPress(find.text(name).first);
    await tester.pumpAndSettle();
    expect(find.text(name), findsNWidgets(3));

    // And long-pressing a truncated value line does too.
    await tester.longPress(find.text('Predictable symmetric'));
    await tester.pumpAndSettle();
    expect(find.text('Predictable symmetric'), findsNWidgets(2));

    // Revealing text must not change the one-header-two-lines card height.
    expect(cardHeights(tester).toSet(), hasLength(1));
    home.dispose();
  });

  testWidgets('leaves a card line that fits plain, without a tooltip', (
    tester,
  ) async {
    final home = controller(
      backend: _HomeBackend(infos: {'n1': instanceInfo(natType: 'Symmetric')}),
    );
    await tester.runAsync(seedNetworks);
    await pumpHome(tester, controller: home, size: const Size(400, 900));
    await settle(tester);

    expect(find.byTooltip('alpha'), findsNothing);
    expect(find.byTooltip('Symmetric'), findsNothing);
    expect(find.byTooltip('Hard P2P · often relayed'), findsNothing);
    expect(find.byTooltip('0 B received · 0 B sent'), findsNothing);
    home.dispose();
  });

  testWidgets('shows the dashboard in four columns at 1000px', (tester) async {
    final home = controller(
      backend: _HomeBackend(infos: {'n1': instanceInfo(natType: 'Symmetric')}),
    );
    await tester.runAsync(seedNetworks);
    await pumpHome(tester, controller: home);
    await settle(tester);

    expect(find.text('1 of 2 running'), findsOneWidget);
    expect(find.text('Virtual IP'), findsOneWidget);
    expect(find.text('10.144.0.2'), findsOneWidget);
    expect(find.text('Symmetric'), findsOneWidget);
    expect(find.text('Hard P2P · often relayed'), findsOneWidget);
    expect(find.textContaining('/s'), findsOneWidget);
    expect(find.text('Networks'), findsOneWidget);
    final cards = [
      for (var index = 0; index < 4; index++)
        tester.getRect(find.byType(DashboardCard).at(index)),
    ];
    expect({for (final card in cards) card.top}, hasLength(1));
    expect(cardHeights(tester).toSet(), hasLength(1));
    home.dispose();
  });

  testWidgets('shows the public address when no network runs', (tester) async {
    final home = controller(backend: _HomeBackend());
    await tester.runAsync(seedNetworks);
    await pumpHome(tester, controller: home);
    await settle(tester);

    expect(find.text('0 of 2 running'), findsOneWidget);
    expect(find.text('Start one to connect.'), findsOneWidget);
    expect(find.text('Public IP'), findsOneWidget);
    expect(find.text('203.0.113.7'), findsOneWidget);
    expect(find.text('Seen by STUN servers'), findsOneWidget);
    expect(find.text('Port restricted cone'), findsOneWidget);
    expect(find.text('Fair P2P · usually direct'), findsOneWidget);
    expect(find.text('No traffic'), findsOneWidget);
    expect(find.text('No network is running.'), findsOneWidget);
    expect(find.byType(DashboardSkeleton), findsNothing);
    expect(find.byTooltip('Detect again'), findsOneWidget);
    expect(cardHeights(tester).toSet(), hasLength(1));
    home.dispose();
  });

  testWidgets('the networks card opens the list', (tester) async {
    final home = controller(backend: _HomeBackend());
    await tester.runAsync(seedNetworks);
    await pumpHome(tester, controller: home);
    await settle(tester);

    await tester.tap(find.text('Networks'));
    await settle(tester);

    expect(find.text('networks route'), findsOneWidget);
    home.dispose();
  });

  testWidgets('the networks card opens the creator when none is saved', (
    tester,
  ) async {
    final home = controller(backend: _HomeBackend());
    await tester.runAsync(() async => saved.init(temporaryStore()));
    await pumpHome(tester, controller: home);
    await settle(tester);

    expect(find.text('No networks'), findsOneWidget);
    expect(find.text('Tap to create one.'), findsOneWidget);
    await tester.tap(find.text('Networks'));
    await settle(tester);

    expect(find.text('create route'), findsOneWidget);
    home.dispose();
  });

  testWidgets('lists About below the dashboard cards', (tester) async {
    final home = controller(backend: _HomeBackend());
    await tester.runAsync(seedNetworks);
    await pumpHome(tester, controller: home);
    await settle(tester);

    // The Logs entry is hidden until its backend can feed it.
    expect(find.text('Logs'), findsNothing);
    expect(find.text('About'), findsOneWidget);
    expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
    expect(find.byIcon(Icons.article_outlined), findsNothing);

    // The group sits below the last card, aligned with the cards' column.
    final links = find.byType(LinkList);
    expect(links, findsOneWidget);
    expect(
      tester.getTopLeft(links).dy,
      greaterThan(tester.getBottomLeft(cardAt(3)).dy),
    );
    expect(tester.getTopLeft(links).dx, tester.getTopLeft(cardAt(0)).dx);
    home.dispose();
  });

  testWidgets('the About row opens its page from the chevron too', (
    tester,
  ) async {
    final home = controller(backend: _HomeBackend());
    await tester.runAsync(seedNetworks);
    await pumpHome(tester, controller: home);
    await settle(tester);

    // Tapping the trailing chevron, not the label, must still navigate.
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await settle(tester);

    expect(find.text('about route'), findsOneWidget);
    home.dispose();
  });

  testWidgets('offers Settings only while the backend is unreachable', (
    tester,
  ) async {
    final home = controller(backend: _UnreachableBackend());
    await tester.runAsync(seedNetworks);
    await pumpHome(tester, controller: home);
    await settle(tester);

    expect(find.text('Unreachable'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await settle(tester);

    expect(find.text('settings route'), findsOneWidget);
    home.dispose();
  });

  testWidgets(
    'keeps manual re-detection available when a running instance reports NAT',
    (tester) async {
      var probeCalls = 0;
      final home = controller(
        backend: _HomeBackend(
          infos: {'n1': instanceInfo(natType: 'Symmetric')},
        ),
        probe: () async {
          probeCalls++;
          return const NatProbe(
            publicAddresses: ['203.0.113.7'],
            natType: NatType.fullCone,
          );
        },
      );
      await tester.runAsync(seedNetworks);
      await pumpHome(tester, controller: home);
      await settle(tester);

      expect(find.text('Symmetric'), findsOneWidget);
      expect(find.byTooltip('Detect again'), findsOneWidget);
      final beforeTap = probeCalls;

      await tester.tap(find.byTooltip('Detect again'));
      await settle(tester);

      expect(probeCalls, beforeTap + 1);
      expect(find.text('Full cone'), findsOneWidget);
      home.dispose();
    },
  );

  testWidgets('disables re-detection while a probe is in flight', (
    tester,
  ) async {
    var gate = Completer<void>();
    final home = controller(
      backend: _HomeBackend(),
      probe: () async {
        await gate.future;
        return const NatProbe(natType: NatType.symmetric);
      },
    );
    await tester.runAsync(seedNetworks);
    await pumpHome(tester, controller: home);
    gate.complete();
    await settle(tester);

    final button = find.widgetWithIcon(IconButton, Icons.refresh_rounded);
    expect(find.text('Symmetric'), findsOneWidget);
    expect(tester.widget<IconButton>(button).onPressed, isNotNull);

    gate = Completer<void>();
    await tester.tap(button);
    await tester.pump();
    expect(tester.widget<IconButton>(button).onPressed, isNull);

    gate.complete();
    await settle(tester);
    expect(tester.widget<IconButton>(button).onPressed, isNotNull);
    home.dispose();
  });

  testWidgets('changing a primitive rebuilds only the label that shows it', (
    tester,
  ) async {
    final home = controller(
      backend: _HomeBackend(infos: {'n1': instanceInfo()}),
    );
    await tester.runAsync(seedNetworks);
    await pumpHome(tester, controller: home);
    await settle(tester);

    final networks = tester.widget<Text>(find.text('1 of 2 running'));
    final traffic = tester.widget<Text>(find.textContaining('/s'));

    home.receiveRate.value = 1024;
    await tester.pump();

    expect(
      tester.widget<Text>(find.textContaining('/s')),
      isNot(same(traffic)),
    );
    expect(tester.widget<Text>(find.text('1 of 2 running')), same(networks));
    home.dispose();
  });

  testWidgets(
    'makes the version banner clickable to upgrade in outdated service mode',
    (tester) async {
      backend_signals.focusServiceSection.value = false;
      addTearDown(() => backend_signals.focusServiceSection.value = false);
      final olderVersion = service_meta.serviceVersion - 1;
      final home = controller(
        backend: _ServiceHomeBackend(),
        probeServiceVersion: () async => olderVersion,
      );
      await tester.runAsync(seedNetworks);
      await pumpHome(tester, controller: home);
      await settle(tester);

      final notice = lookupAppLocalizations(const Locale('en'))
          .homeServiceUpgradeNotice(service_meta.serviceVersion);
      expect(find.text('Running in service mode'), findsOneWidget);
      expect(find.text('Service v$olderVersion'), findsOneWidget);
      expect(find.text(notice), findsOneWidget);
      expect(find.byIcon(Icons.upgrade_rounded), findsOneWidget);

      final bannerCard = tester.widget<CardSurface>(
        find.byType(CardSurface).first,
      );
      expect(bannerCard.onTap, isNotNull);

      await tester.tap(find.text(notice));
      await settle(tester);

      expect(find.text('settings route'), findsOneWidget);
      expect(backend_signals.focusServiceSection.value, isTrue);
      home.dispose();
    },
  );

  testWidgets(
    'keeps the version banner non-clickable when service is up to date or in app mode',
    (tester) async {
      final upToDateServiceHome = controller(
        backend: _ServiceHomeBackend(),
        probeServiceVersion: () async => service_meta.serviceVersion,
      );
      await tester.runAsync(seedNetworks);
      await pumpHome(tester, controller: upToDateServiceHome);
      await settle(tester);

      expect(
        tester.widget<CardSurface>(find.byType(CardSurface).first).onTap,
        isNull,
      );
      expect(find.byIcon(Icons.upgrade_rounded), findsNothing);
      upToDateServiceHome.dispose();

      final appHome = controller(
        backend: _HomeBackend(),
        probeServiceVersion: () async => service_meta.serviceVersion - 1,
      );
      await pumpHome(tester, controller: appHome);
      await settle(tester);

      expect(
        tester.widget<CardSurface>(find.byType(CardSurface).first).onTap,
        isNull,
      );
      expect(find.byIcon(Icons.upgrade_rounded), findsNothing);
      appHome.dispose();
    },
  );

  testWidgets(
    'shows Runtime logs above About only when log level is not silent',
    (tester) async {
      settings.behavior.setLogLevel(RuntimeLogLevel.off);
      addTearDown(() => settings.behavior.setLogLevel(RuntimeLogLevel.off));
      final home = controller(backend: _HomeBackend());
      await pumpHome(tester, controller: home);
      await settle(tester);

      expect(find.text('Runtime logs'), findsNothing);
      expect(find.text('About'), findsOneWidget);

      settings.behavior.setLogLevel(RuntimeLogLevel.info);
      await tester.pump();

      final runtimeLogs = find.text('Runtime logs');
      final about = find.text('About');
      expect(runtimeLogs, findsOneWidget);
      expect(
        tester.getTopLeft(runtimeLogs).dy,
        lessThan(tester.getTopLeft(about).dy),
        reason: 'Runtime logs sits above About',
      );

      await tester.tap(runtimeLogs);
      await settle(tester);
      expect(find.text('runtime logs route'), findsOneWidget);

      home.dispose();
    },
  );

  testWidgets(
    'uses onErrorContainer on unreachable Settings button and supports IP copy, arrow, and tabular figures',
    (tester) async {
      final l10n = lookupAppLocalizations(const Locale('en'));
      final copied = mockClipboard();
      final unreachable = controller(backend: _UnreachableBackend());
      await tester.runAsync(seedNetworks);
      await pumpHome(tester, controller: unreachable);
      await settle(tester);

      final settingsButton = tester.widget<M3EButton>(
        find.widgetWithText(M3EButton, 'Settings'),
      );
      final scheme = Theme.of(tester.element(find.text('Settings')))
          .colorScheme;
      expect(
        settingsButton.decoration?.foregroundColor?.resolve({}),
        scheme.onErrorContainer,
      );
      unreachable.dispose();

      final running = controller(
        backend: _HomeBackend(infos: {'n1': instanceInfo()}),
      );
      await pumpHome(tester, controller: running);
      await settle(tester);

      expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
      final ipText = tester.widget<SelectableText>(find.byType(SelectableText));
      expect(
        ipText.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      expect(cardHeights(tester).toSet(), hasLength(1));

      // Top and bottom visual padding inside DashboardCard stay symmetric at 16dp.
      final firstCard = tester.getRect(cardAt(0));
      final firstIcon = tester.getRect(
        find.descendant(
          of: cardAt(0),
          matching: find.byIcon(Icons.hub_rounded),
        ),
      );
      final iconContainerTop = firstIcon.center.dy - 16;
      expect(iconContainerTop - firstCard.top, closeTo(16, 0.5));
      final supporting = tester.getRect(
        find.descendant(of: cardAt(0), matching: find.text('alpha')),
      );
      expect(firstCard.bottom - supporting.bottom, closeTo(16, 0.5));

      await tester.tap(find.byTooltip(l10n.homeCopyIp));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(copied, ['10.144.0.2']);
      expect(find.text(l10n.homeIpCopied('10.144.0.2')), findsOneWidget);
      running.dispose();
    },
  );
}

/// A stand-in for the page another route shows.
class _Route extends StatelessWidget {
  const _Route(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => Scaffold(body: Text(name));
}
