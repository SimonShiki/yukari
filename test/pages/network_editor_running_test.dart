import 'package:flutter_test/flutter_test.dart';
import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals.dart';
import 'package:yukari/controllers/networks/network_editor_controller.dart';
import 'package:yukari/l10n/l10n.dart';
import 'package:yukari/pages/bookmarks/bookmarks_page.dart';
import 'package:yukari/pages/networks/network_editor_page.dart';
import 'package:yukari/pages/networks/network_instance_page.dart';
import 'package:yukari/pages/networks/widgets/network_card/predictive_back_gesture_detector.dart';
import 'package:yukari/router.dart';
import 'package:yukari/signals/instances.dart';
import 'package:yukari/signals/networks.dart' as saved;
import 'package:yukari/widgets/restart_bar/restart_bar.dart';
import 'package:yukari_core/backend/backend.dart';

import '../fake_backend.dart';
import '../networks_fixture.dart';
import '../router_support.dart';
import 'network_detail_support.dart';
import 'network_test_support.dart' hide pumpApp;

void main() {
  useDeterministicCursor();
  useRealDetailRouter();

  Future<({NetworkEditorController controller, FakeBackend backend})>
  pumpRunningEditor(WidgetTester tester, {Size? size}) async {
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    await tester.runAsync(seedNetworks);
    final backend = FakeBackend();
    await tester.runAsync(() async {
      await backend.start('n1', saved.networks.peek()['n1']!);
      await backend.start('n2', saved.networks.peek()['n2']!);
      await refreshInstances(backend);
    });
    final controller = NetworkEditorController(
      id: 'n1',
      showMessage: (_) {},
      backend: signal<NetworkBackend>(backend),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: NetworkEditorPage(id: 'n1', controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    return (controller: controller, backend: backend);
  }

  testWidgets(
    'running editor shows Apply for hot edits, switches to Restart on non-hot edits, and reverts',
    (tester) async {
      await pumpRunningEditor(tester);

      expect(find.byType(M3EHorizontalFloatingToolbar), findsNothing);

      // Hot-patchable edit shows unified label + Apply button.
      await tester.enterText(field(strings.networkHostname), 'phone-host');
      await tester.pumpAndSettle();

      expect(find.byType(M3EHorizontalFloatingToolbar), findsOneWidget);
      expect(find.text(strings.networkApplyRequired), findsOneWidget);
      expect(find.byTooltip(strings.networkApplyNotice), findsOneWidget);
      expect(find.text(strings.networkDiscard), findsOneWidget);
      expect(find.text(strings.networkApply), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Adding a restart-required edit switches button to Restart network to apply.
      await tester.enterText(field(strings.networkName), 'alpha-renamed');
      await tester.pumpAndSettle();

      expect(find.text(strings.networkApplyRequired), findsOneWidget);
      expect(find.byTooltip(strings.networkRestartNotice), findsOneWidget);
      expect(find.text(strings.networkSaveAndRestart), findsOneWidget);

      // Reverting the restart-required field switches back to Apply.
      await tester.enterText(field(strings.networkName), 'alpha');
      await tester.pumpAndSettle();

      expect(find.text(strings.networkApply), findsOneWidget);
      expect(find.byTooltip(strings.networkApplyNotice), findsOneWidget);
    },
  );

  testWidgets(
    'RestartBar fits 360px phone width without overflow in both modes',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      for (final locale in const [Locale('en'), Locale('zh')]) {
        final l10n = lookupAppLocalizations(locale);
        for (final (tooltip, applyText) in [
          (l10n.networkApplyNotice, l10n.networkApply),
          (l10n.networkRestartNotice, l10n.networkSaveAndRestart),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              locale: locale,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                floatingActionButtonLocation:
                    FloatingActionButtonLocation.centerFloat,
                floatingActionButton: RestartBar(
                  visible: () => true,
                  applying: () => false,
                  noticeTooltip: tooltip,
                  label: l10n.networkApplyRequired,
                  discardLabel: l10n.networkDiscard,
                  applyLabel: applyText,
                  onDiscard: () {},
                  onApply: () {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(M3EHorizontalFloatingToolbar), findsOneWidget);
          expect(find.text(l10n.networkApplyRequired), findsOneWidget);
          expect(find.text(l10n.networkDiscard), findsOneWidget);
          expect(find.text(applyText), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets('discard resets edited fields and hides the restart bar', (
    tester,
  ) async {
    final (:controller, :backend) = await pumpRunningEditor(tester);

    await tester.enterText(field(strings.networkHostname), 'temp-host');
    await tester.pumpAndSettle();
    expect(find.byType(M3EHorizontalFloatingToolbar), findsOneWidget);

    await tester.tap(find.text(strings.networkDiscard));
    await tester.pumpAndSettle();

    expect(find.byType(M3EHorizontalFloatingToolbar), findsNothing);
    expect(find.text('temp-host'), findsNothing);
    expect(controller.working.peek()!.hostname, isNull);
    expect(backend.stopped, isEmpty);
  });

  testWidgets(
    'Save and Restart validates both tabs, switches to invalid Basic tab, and restarts when valid',
    (tester) async {
      final (:controller, :backend) = await pumpRunningEditor(tester);

      // Make Basic tab invalid while also staging a valid edit.
      await tester.enterText(field(strings.networkHostname), 'next-host');
      await tester.enterText(field(strings.networkName), '');
      await tester.pumpAndSettle();

      // Switch to Advanced tab, then tap Apply (only hostname is accepted in working).
      await tester.tap(find.text(strings.networkAdvanced));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.networkApply));
      await tester.pumpAndSettle();

      // Switched back to Basic tab and did not apply/restart.
      expect(backend.stopped, isEmpty);
      expect(backend.patched, isEmpty);
      expect(find.byType(M3EHorizontalFloatingToolbar), findsOneWidget);
      expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 0);

      // Fix Basic tab with a new network name (restart-required) and tap Restart network to apply.
      await tester.enterText(field(strings.networkName), 'alpha-2');
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text(strings.networkSaveAndRestart));
        await tester.pump();
        for (var i = 0; i < 100 && controller.applying.value; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      });
      await tester.pumpAndSettle();

      expect(backend.stopped, ['n1']);
      expect(backend.started.keys, containsAll(['n1', 'n2']));
      expect(backend.started['n1']!.networkName, 'alpha-2');
      expect(backend.started['n1']!.hostname, 'next-host');
      expect(find.byType(M3EHorizontalFloatingToolbar), findsNothing);
    },
  );

  testWidgets('Apply validates both tabs and hot-patches without stopping', (
    tester,
  ) async {
    final (:controller, :backend) = await pumpRunningEditor(tester);

    await tester.enterText(field(strings.networkHostname), 'live-host');
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      await tester.tap(find.text(strings.networkApply));
      await tester.pump();
      for (var i = 0; i < 100 && controller.applying.value; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    });
    await tester.pumpAndSettle();

    expect(backend.stopped, isEmpty);
    expect(backend.patched, hasLength(1));
    expect(backend.started['n1']!.hostname, 'live-host');
    expect(find.byType(M3EHorizontalFloatingToolbar), findsNothing);
  });

  testWidgets(
    'predictive back declines with pending changes and prompts before leaving',
    (tester) async {
      await tester.runAsync(seedNetworks);
      final backend = FakeBackend();
      await tester.runAsync(() async {
        await backend.start('n1', saved.networks.peek()['n1']!);
        await refreshInstances(backend);
      });
      await pumpApp(tester, size: realRouterWindow);
      await tester.tap(find.byTooltip(strings.cardMoreOptions('alpha')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.commonEdit));
      await tester.pumpAndSettle();
      expect(find.byType(NetworkEditorPage), findsOneWidget);

      await tester.enterText(field(strings.networkHostname), 'pending-host');
      await tester.pumpAndSettle();

      await backGesture(tester, 'startBackGesture', 0);
      expect(transitionOf(tester).gesture.phase, PredictiveBackPhase.idle);
      await backGesture(tester, 'updateBackGestureProgress', 0.5);
      await backGesture(tester, 'commitBackGesture');
      await tester.pumpAndSettle();

      expect(find.text(strings.networkDiscardPendingTitle), findsOneWidget);

      await tester.tap(find.text(strings.networkKeepEditing));
      await tester.pumpAndSettle();
      expect(find.byType(NetworkEditorPage), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(strings.networkDiscard),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NetworkEditorPage), findsNothing);
      expect(saved.networks.peek()['n1']!.hostname, isNull);
    },
  );

  testWidgets(
    'subsequent edits while toolbar is visible do not rebuild Scaffold or RestartBar',
    (tester) async {
      await pumpRunningEditor(tester);

      await tester.enterText(field(strings.networkHostname), 'first');
      await tester.pumpAndSettle();

      final scaffold = tester.widget(
        find.descendant(
          of: find.byType(NetworkEditorPage),
          matching: find.byType(Scaffold),
        ),
      );
      final bar = tester.widget(find.byType(RestartBar));

      await tester.enterText(field(strings.networkHostname), 'second');
      await tester.pumpAndSettle();

      expect(
        identical(
          tester.widget(
            find.descendant(
              of: find.byType(NetworkEditorPage),
              matching: find.byType(Scaffold),
            ),
          ),
          scaffold,
        ),
        isTrue,
      );
      expect(identical(tester.widget(find.byType(RestartBar)), bar), isTrue);
    },
  );

  testWidgets(
    'desktop branch switch discards running network draft when confirmed',
    (tester) async {
      await tester.runAsync(seedNetworks);
      final backend = FakeBackend();
      await tester.runAsync(() async {
        await backend.start('n1', saved.networks.peek()['n1']!);
        await refreshInstances(backend);
      });

      appRouter.go('/networks');
      addTearDown(() => appRouter.go('/'));
      await pumpApp(tester, size: const Size(1200, 800));

      expect(find.byType(NetworkInstancePage), findsOneWidget);
      await tester.tap(find.byTooltip(strings.commonEdit));
      await tester.pumpAndSettle();
      expect(find.byType(NetworkEditorPage), findsOneWidget);

      await tester.enterText(field(strings.networkHostname), 'desktop-draft');
      await tester.pumpAndSettle();
      expect(find.byType(M3EHorizontalFloatingToolbar), findsOneWidget);

      // Switch to Bookmarks via NavigationRail -> prompts to discard.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text(strings.navBookmarks),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(strings.networkDiscardPendingTitle), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(strings.networkDiscard),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BookmarksPage), findsOneWidget);

      // Return to Networks: the draft must be discarded, not left behind.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text(strings.navNetworks),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NetworkEditorPage), findsOneWidget);
      expect(find.text('desktop-draft'), findsNothing);
      expect(find.byType(M3EHorizontalFloatingToolbar), findsNothing);
      expect(saved.networks.peek()['n1']!.hostname, isNull);

      // Switching away again succeeds immediately with no dialog.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text(strings.navBookmarks),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(strings.networkDiscardPendingTitle), findsNothing);
      expect(find.byType(BookmarksPage), findsOneWidget);
    },
  );

  testWidgets(
    'desktop branch switch discards invalid stopped input while keeping valid edits',
    (tester) async {
      await tester.runAsync(seedNetworks);
      appRouter.go('/networks');
      addTearDown(() => appRouter.go('/'));
      await pumpApp(tester, size: const Size(1200, 800));

      await saving(
        tester,
        () => tester.enterText(field(strings.networkHostname), 'valid-host'),
      );
      await tester.enterText(field(strings.networkName), '');
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text(strings.navBookmarks),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(strings.networkDiscardTitle), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(strings.networkDiscard),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BookmarksPage), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text(strings.navNetworks),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('alpha'), findsWidgets);
      expect(find.text('valid-host'), findsOneWidget);

      // Switching away again succeeds immediately with no dialog.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text(strings.navBookmarks),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(strings.networkDiscardTitle), findsNothing);
      expect(find.byType(BookmarksPage), findsOneWidget);
    },
  );
}
