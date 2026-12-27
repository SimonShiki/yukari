import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/services.dart' show MethodCall, StandardMethodCodec;
import 'package:flutter_test/flutter_test.dart';
import 'package:m3e_core/m3e_core.dart'
    show M3EContainer, M3EDockedToolbar, M3EFabMenu;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari/controllers/networks/network_page_controller.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari/pages/networks/network_editor_page.dart';
import 'package:yukari/pages/networks/network_instance_page.dart';
import 'package:yukari/pages/networks/editor_exit_guard.dart';
import 'package:yukari/pages/networks/network_page_dialogs.dart';
import 'package:yukari/pages/networks/networks_page.dart';
import 'package:yukari/pages/networks/widgets/network_drop_overlay.dart';
import 'package:yukari/pages/networks/widgets/network_drop_zone.dart';
import 'package:yukari/share/share_document.dart';
import 'package:yukari/share/share_routes.dart';
import 'package:yukari/signals/networks.dart' as saved;
import 'package:yukari/pages/networks/widgets/network_card/network_card.dart';
import 'package:yukari/pages/networks/widgets/network_card/network_card_list.dart';
import 'package:yukari/widgets/inline_banner/inline_banner.dart';
import 'package:yukari/widgets/selection/selection_fab_menu.dart';

import '../fake_backend.dart';
import '../networks_fixture.dart';
import 'network_test_support.dart';

/// Pumps bounded frames: the wide pane keeps a frame animating, so
/// `pumpAndSettle` would never return.
Future<void> pumpWide(WidgetTester tester) async {
  for (var frame = 0; frame < 6; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  useDeterministicCursor();

  late List<String> navigated;
  late List<String> messages;
  late List<Network> warnings;
  late List<List<Network>> confirmed;

  /// The list's controller, with the delete confirmation recorded in
  /// [confirmed] and answered by [confirmDelete], which defaults to approving.
  NetworkPageController build({
    required FakeBackend backend,
    bool Function()? invalidInput,
    Future<bool> Function()? confirmDiscardDialog,
    Future<bool> Function(List<Network>)? confirmDelete,
  }) => NetworkPageController(
    navigate: (route, id) => navigated.add(id == null ? route : '$route:$id'),
    showMessage: messages.add,
    confirmDelete: (networks) {
      confirmed.add(networks);
      return (confirmDelete ?? (_) async => true)(networks);
    },
    showTunPermissionWarning: (network) async => warnings.add(network),
    backend: backend,
    invalidInput: invalidInput,
    confirmDiscardDialog: confirmDiscardDialog,
  );

  Future<NetworkPageController> pumpList(
    WidgetTester tester, {
    required Size size,
    FakeBackend? backend,
    bool Function()? invalidInput,
    Future<bool> Function()? confirmDiscardDialog,
    Future<bool> Function(List<Network>)? confirmDelete,
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = build(
      backend: backend ?? FakeBackend(),
      invalidInput: invalidInput,
      confirmDiscardDialog: confirmDiscardDialog,
      confirmDelete: confirmDelete,
    );
    addTearDown(controller.dispose);
    controller.start();
    await pumpApp(tester, NetworksPage(controller: controller), settle: settle);
    return controller;
  }

  setUp(() {
    navigated = [];
    messages = [];
    warnings = [];
    confirmed = [];
  });

  /// The labels the selection's floating menu offers, read without opening it.
  List<String> selectionLabels(WidgetTester tester) => [
    for (final item in tester.widget<M3EFabMenu>(find.byType(M3EFabMenu)).items)
      item.label,
  ];

  /// Opens the selection's menu and taps the item labelled [label].
  ///
  /// Its items stagger in on real timers, and the confirmation and store
  /// writes are real futures, so both run outside the fake clock; the ids the
  /// action marked say when it is done.
  Future<void> tapSelectionItem(
    WidgetTester tester,
    NetworkPageController controller,
    String label,
  ) async {
    await tester.runAsync(() async {
      await tester.tap(find.byTooltip(strings.selectionActions));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await tester.pump();
      await tester.tap(find.text(label));
      for (
        var turn = 0;
        turn < 100 && controller.deleting.value.isNotEmpty;
        turn++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
    });
    await tester.pumpAndSettle();
  }

  testWidgets('narrow windows open the route instead of a detail pane', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    final controller = await pumpList(tester, size: const Size(400, 780));
    await controller.refresh();
    await tester.pumpAndSettle();

    expect(find.byType(NetworkEditorPage), findsNothing);
    // No pane, so no row is highlighted and one tap opens the detail.
    expect(
      tester
          .widget<NetworkCardList>(find.byType(NetworkCardList))
          .selectedIndices,
      isEmpty,
    );

    await tester.tap(find.text('beta'));
    await tester.pumpAndSettle();

    expect(navigated, ['network-edit:n2']);
  });

  testWidgets('wide windows show the selected network beside the list', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    var running = false;
    final controller = await pumpList(
      tester,
      size: const Size(1000, 800),
      backend: FakeBackend(
        collected: () => running
            ? {
                'n1': {'running': true},
              }
            : {},
      ),
      // The editor pane keeps the tree animating, so settle by hand.
      settle: false,
    );
    await tester.runAsync(controller.refresh);
    await tester.pump(const Duration(milliseconds: 100));

    // The first network is selected and stopped, so its editor shows.
    expect(find.byType(NetworkEditorPage), findsOneWidget);
    expect(find.byType(NetworkInstancePage), findsNothing);

    running = true;
    await tester.runAsync(controller.refresh);
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(NetworkInstancePage), findsOneWidget);
    expect(find.byType(NetworkEditorPage), findsNothing);
    expect(navigated, isEmpty);
  });

  testWidgets('a deselect on wide windows keeps the pane and asks nothing', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext pageContext;
    late NetworkPageController controller;
    controller = NetworkPageController(
      navigate: (route, id) => navigated.add(id == null ? route : '$route:$id'),
      showMessage: messages.add,
      confirmDelete: (_) async => true,
      showTunPermissionWarning: (_) async {},
      backend: FakeBackend(),
      isWide: () => true,
      invalidInput: () =>
          hasInvalidInput(paneGuardKey(controller.selectedId.value ?? '')),
      confirmDiscardDialog: () => confirmDiscardChanges(pageContext),
    );
    addTearDown(controller.dispose);
    controller.start();
    await pumpApp(
      tester,
      Builder(
        builder: (context) {
          pageContext = context;
          return NetworksPage(controller: controller);
        },
      ),
      settle: false,
    );
    await tester.runAsync(controller.refresh);
    await tester.pump(const Duration(milliseconds: 100));

    // The pane's editor holds invalid input, so a deselect that consulted the
    // exit guard would prompt.
    await tester.enterText(
      find.widgetWithText(TextFormField, strings.networkName),
      '',
    );
    await tester.pump(const Duration(milliseconds: 100));

    // Tapping the selected row makes the list re-emit "nothing selected".
    await tester.tap(find.text('alpha'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(strings.networkDiscardTitle), findsNothing);
    expect(controller.selectedId.value, 'n1');
    expect(find.byType(NetworkEditorPage), findsOneWidget);
  });

  testWidgets('the detail pane tab belongs to the list controller', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    final controller = await pumpList(
      tester,
      size: const Size(1000, 800),
      backend: FakeBackend(
        collected: () => {
          'n1': {'running': true},
        },
      ),
      settle: false,
    );
    await tester.runAsync(controller.refresh);
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(NetworkInstancePage), findsOneWidget);
    expect(controller.instanceTab.value, InstanceTab.peers);

    // The pane's own tab controller writes back to the list controller.
    await tester.tap(find.text(strings.networkLogs));
    await tester.pump(const Duration(milliseconds: 400));

    expect(controller.instanceTab.value, InstanceTab.logs);

    // And the list controller drives the pane the other way.
    controller.instanceTab.value = InstanceTab.peers;
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 0);
  });

  testWidgets('the row menu edits and logs in the wide pane', (tester) async {
    await tester.runAsync(seedNetworks);
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var running = false;
    final controller = NetworkPageController(
      navigate: (route, id) => navigated.add(id == null ? route : '$route:$id'),
      showMessage: messages.add,
      confirmDelete: (_) async => true,
      showTunPermissionWarning: (_) async {},
      backend: FakeBackend(
        collected: () => running
            ? {
                'n1': {'running': true},
              }
            : {},
      ),
      isWide: () => true,
    );
    addTearDown(controller.dispose);
    controller.start();
    await pumpApp(tester, NetworksPage(controller: controller), settle: false);
    await tester.runAsync(controller.refresh);
    await pumpWide(tester);

    // The first network is selected, so its editor is already in the pane.
    expect(find.text(strings.networkEditNamed('alpha')), findsOneWidget);

    // Edit from the second row's menu moves the pane, without a route.
    await tester.tap(find.byTooltip(strings.cardMoreOptions('beta')));
    await pumpWide(tester);
    await tester.tap(find.text(strings.commonEdit));
    await pumpWide(tester);

    expect(find.text(strings.networkEditNamed('beta')), findsOneWidget);
    expect(navigated, isEmpty);

    // A second row tap switches the pane back.
    await tester.tap(find.text('alpha'));
    await pumpWide(tester);

    expect(find.text(strings.networkEditNamed('alpha')), findsOneWidget);

    // Once it runs, the menu's Log opens the pane's logs tab.
    running = true;
    await tester.runAsync(controller.refresh);
    await pumpWide(tester);
    await tester.tap(find.byTooltip(strings.cardMoreOptions('alpha')));
    await pumpWide(tester);
    await tester.tap(find.text(strings.cardLog));
    await pumpWide(tester);

    expect(controller.instanceTab.value, InstanceTab.logs);
    expect(find.byType(NetworkInstancePage), findsOneWidget);
    expect(find.text(strings.networkNoEvents), findsOneWidget);
    expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 1);
    expect(navigated, isEmpty);
  });

  testWidgets('a failed refresh shows the banner and can retry', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    final backend = CountingBackend(failCollect: true);
    final controller = await pumpList(
      tester,
      size: const Size(400, 780),
      backend: backend,
    );

    await tester.runAsync(controller.refresh);
    await tester.pumpAndSettle();

    expect(find.byType(InlineBanner), findsOneWidget);
    expect(find.byType(MaterialBanner), findsNothing);
    expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
    expect(find.textContaining('boom'), findsOneWidget);

    final before = backend.collects;
    await tester.runAsync(() async {
      await tester.tap(find.text(strings.commonRetry));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    });

    expect(backend.collects, greaterThan(before));
  });

  testWidgets('leaving invalid input in the pane asks exactly once', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    var asked = 0;
    await pumpList(
      tester,
      size: const Size(1000, 800),
      invalidInput: () => true,
      confirmDiscardDialog: () async {
        asked++;
        return false;
      },
    );

    await tester.tap(find.text('beta').first);
    await tester.pumpAndSettle();

    expect(asked, 1);
  });

  testWidgets('the create menu offers create, import and scan', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpList(tester, size: const Size(400, 780));

    await tester.tap(find.byTooltip(strings.networkAdd));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
    expect(find.byIcon(Icons.file_open_rounded), findsOneWidget);
    expect(find.text(strings.networkCreateManually), findsOneWidget);
    expect(find.text(strings.networkImportFile), findsOneWidget);
    expect(find.text(strings.networkScanQr), findsOneWidget);

    await tester.tap(find.text(strings.networkCreateManually));
    await tester.pumpAndSettle();
    expect(navigated, ['/networks/create']);

    await tester.tap(find.byTooltip(strings.networkAdd));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.networkScanQr));
    await tester.pumpAndSettle();

    expect(navigated, ['/networks/create', shareReceivePath]);
    expect(
      messages,
      isEmpty,
      reason: 'the scan opens the receiver, it reports',
    );
  });

  testWidgets('the row menu shares a network as a QR code', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpList(tester, size: const Size(400, 780));

    await tester.tap(find.byTooltip(strings.cardMoreOptions('alpha')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.cardShareQr));
    await tester.pumpAndSettle();

    expect(navigated, [shareSendPath(ShareKind.network, 'n1')]);
  });

  testWidgets('the app bar offers selection while there are networks', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpList(tester, size: const Size(400, 780));

    // The app bar carries no refresh action: the timer and the retry banner
    // keep the status fresh.
    expect(find.byIcon(Icons.refresh_rounded), findsNothing);
    expect(find.byTooltip(strings.selectionEnter), findsOneWidget);
  });

  testWidgets('the select action turns the list into a selection', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    final controller = await pumpList(tester, size: const Size(400, 780));

    await tester.tap(find.byTooltip(strings.selectionEnter));
    await tester.pumpAndSettle();

    expect(controller.selection.selecting.value, isTrue);
    expect(find.text(strings.selectionSelected(0)), findsOneWidget);
    // The selection's menu takes the create menu's place, offering both
    // actions; the menu it replaced is gone with its tooltip.
    expect(find.byType(SelectionFabMenu), findsOneWidget);
    expect(selectionLabels(tester), [
      strings.selectionShare,
      strings.selectionDelete,
    ]);
    expect(find.byTooltip(strings.networkAdd), findsNothing);
    expect(find.byType(M3EDockedToolbar), findsNothing);
  });

  testWidgets('selection swaps the bars without rebuilding the page', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    final controller = await pumpList(tester, size: const Size(400, 780));
    final scaffold = find.descendant(
      of: find.byType(NetworksPage),
      matching: find.byType(Scaffold),
    );
    final page = tester.widget(scaffold);

    await tester.tap(find.byTooltip(strings.selectionEnter));
    await tester.pumpAndSettle();
    controller.selection.toggle('n1');
    await tester.pumpAndSettle();

    expect(identical(tester.widget(scaffold), page), isTrue);
    expect(find.text(strings.selectionSelected(1)), findsOneWidget);

    controller.selection.exit();
    await tester.pumpAndSettle();
    expect(identical(tester.widget(scaffold), page), isTrue);
    expect(find.byType(SelectionFabMenu), findsNothing);
    expect(find.byTooltip(strings.selectionEnter), findsOneWidget);
  });

  testWidgets('tapping a card selects it', (tester) async {
    await tester.runAsync(seedNetworks);
    final controller = await pumpList(tester, size: const Size(400, 780));
    await tester.tap(find.byTooltip(strings.selectionEnter));
    await tester.pumpAndSettle();

    await tester.tap(find.text('alpha'));
    await tester.pumpAndSettle();
    expect(find.text(strings.selectionSelected(1)), findsOneWidget);

    await tester.tap(find.text('beta'));
    await tester.pumpAndSettle();

    expect(find.text(strings.selectionSelected(2)), findsOneWidget);
    expect(controller.selection.ids.value, {'n1', 'n2'});
    expect(navigated, isEmpty, reason: 'a selected row opens nothing');

    // A second tap takes it back out.
    await tester.tap(find.text('alpha'));
    await tester.pumpAndSettle();
    expect(find.text(strings.selectionSelected(1)), findsOneWidget);
  });

  testWidgets('a reorder is ignored while the list selects', (tester) async {
    await tester.runAsync(seedNetworks);
    final controller = await pumpList(tester, size: const Size(400, 780));
    await tester.tap(find.byTooltip(strings.selectionEnter));
    await tester.pumpAndSettle();

    tester
        .widget<NetworkCardList>(find.byType(NetworkCardList))
        .onReorder(1, 0);
    await tester.pump();

    expect(controller.cards.value.map((card) => card.id), ['n1', 'n2']);
  });

  testWidgets('the selection shares as one bundle', (tester) async {
    await tester.runAsync(
      () => seedWith({
        'n1': shareableNetwork('alpha'),
        'n2': shareableNetwork('beta'),
      }),
    );
    final controller = await pumpList(tester, size: const Size(400, 780));
    await tester.tap(find.byTooltip(strings.selectionEnter));
    await tester.pumpAndSettle();
    await tester.tap(find.text('alpha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('beta'));
    await tester.pumpAndSettle();

    await tapSelectionItem(tester, controller, strings.selectionShare);

    expect(navigated, [
      shareSendPaths(ShareKind.network, ['n1', 'n2']),
    ]);
    // The sender is what the user asked for, so the list stops selecting.
    expect(controller.selection.selecting.value, isFalse);
  });

  /// Pumps the list over two seeded networks and selects both.
  Future<NetworkPageController> pumpSelecting(
    WidgetTester tester, {
    FakeBackend? backend,
    Future<bool> Function(List<Network>)? confirmDelete,
  }) async {
    await tester.runAsync(seedNetworks);
    final controller = await pumpList(
      tester,
      size: const Size(400, 780),
      backend: backend,
      confirmDelete: confirmDelete,
    );
    await tester.runAsync(controller.refresh);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(strings.selectionEnter));
    await tester.pumpAndSettle();
    await tester.tap(find.text('alpha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('beta'));
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('the selection deletes every network behind one question', (
    tester,
  ) async {
    final backend = FakeBackend(
      collected: () => {
        'n1': {'running': true},
      },
    );
    final controller = await pumpSelecting(tester, backend: backend);

    await tapSelectionItem(tester, controller, strings.selectionDelete);

    expect(confirmed.single.map((network) => network.networkName), [
      'alpha',
      'beta',
    ]);
    // The network that runs is stopped before the store forgets it.
    expect(backend.stopped, ['n1']);
    expect(saved.networks.value, isEmpty);
    expect(controller.deleting.value, isEmpty);
    expect(controller.selection.selecting.value, isFalse);
    expect(find.byType(SelectionFabMenu), findsNothing);
    expect(messages, isEmpty);
  });

  testWidgets('a refused deletion keeps the networks and the selection', (
    tester,
  ) async {
    final backend = FakeBackend();
    final controller = await pumpSelecting(
      tester,
      backend: backend,
      confirmDelete: (_) async => false,
    );

    await tapSelectionItem(tester, controller, strings.selectionDelete);

    expect(confirmed.single, hasLength(2));
    expect(saved.networks.value.keys, ['n1', 'n2']);
    expect(backend.stopped, isEmpty);
    expect(controller.deleting.value, isEmpty);
    expect(controller.selection.selecting.value, isTrue);
    expect(find.byType(SelectionFabMenu), findsOneWidget);
    expect(messages, isEmpty);
  });

  testWidgets('a batch delete the store refuses is reported once', (
    tester,
  ) async {
    await tester.runAsync(seedWithFailingWrites);
    final controller = await pumpList(tester, size: const Size(400, 780));
    await tester.runAsync(controller.refresh);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(strings.selectionEnter));
    await tester.pumpAndSettle();
    await tester.tap(find.text('alpha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('beta'));
    await tester.pumpAndSettle();

    await tapSelectionItem(tester, controller, strings.selectionDelete);

    expect(saved.networks.value.keys, ['n1', 'n2']);
    expect(messages, [strings.controllerDeleteSelectedFailed]);
    expect(controller.deleting.value, isEmpty);
    expect(controller.selection.selecting.value, isTrue);
  });

  testWidgets('close and the back gesture both leave selection', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    final controller = await pumpList(tester, size: const Size(400, 780));

    await tester.tap(find.byTooltip(strings.selectionEnter));
    await tester.pumpAndSettle();
    // The selection's menu takes the create menu's place while selecting, and
    // gives it back on leaving.
    expect(find.byType(SelectionFabMenu), findsOneWidget);
    expect(find.byTooltip(strings.networkAdd), findsNothing);

    await tester.tap(find.byTooltip(strings.selectionExit));
    await tester.pumpAndSettle();

    expect(controller.selection.selecting.value, isFalse);
    expect(find.byTooltip(strings.selectionEnter), findsOneWidget);
    expect(find.byType(SelectionFabMenu), findsNothing);
    expect(find.byTooltip(strings.networkAdd), findsOneWidget);

    await tester.tap(find.byTooltip(strings.selectionEnter));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(controller.selection.selecting.value, isFalse);
    expect(find.byTooltip(strings.selectionEnter), findsOneWidget);
    expect(find.byTooltip(strings.networkAdd), findsOneWidget);
  });

  testWidgets('the wide pane stays on its network while selecting', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    final controller = await pumpList(
      tester,
      size: const Size(1000, 800),
      settle: false,
    );
    await tester.runAsync(controller.refresh);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(NetworkEditorPage), findsOneWidget);

    await tester.tap(find.byTooltip(strings.selectionEnter));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('beta'));
    await tester.pump(const Duration(milliseconds: 400));

    // Selecting is not opening: the pane keeps the network it showed, so the
    // editor's input is never dropped.
    expect(controller.selectedId.value, 'n1');
    expect(controller.selection.ids.value, {'n2'});
    expect(find.text(strings.networkDiscardTitle), findsNothing);
    // The create menu has no FAB on a wide window, yet selecting still offers
    // the selection's actions there.
    expect(find.byType(SelectionFabMenu), findsOneWidget);
    expect(selectionLabels(tester), [
      strings.selectionShare,
      strings.selectionDelete,
    ]);
  });

  testWidgets('the delete dialog asks, and a cancel keeps the network', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    late BuildContext context;
    await pumpApp(
      tester,
      Builder(
        builder: (context_) {
          context = context_;
          return const SizedBox.shrink();
        },
      ),
    );

    final dialog = confirmDeleteNetworks(context, [
      Network()..networkName = 'alpha',
    ]);
    await tester.pumpAndSettle();

    expect(find.text(strings.networkDeleteTitle), findsOneWidget);
    expect(
      find.text(strings.networkDeleteDescription('alpha')),
      findsOneWidget,
    );

    // Deleting is destructive, so the confirm wears the theme's error pair.
    final confirm = find.widgetWithText(FilledButton, strings.commonDelete);
    final button = tester.widget<FilledButton>(confirm);
    final scheme = Theme.of(tester.element(confirm)).colorScheme;
    expect(button.style?.backgroundColor?.resolve({}), scheme.error);
    expect(button.style?.foregroundColor?.resolve({}), scheme.onError);

    await tester.tap(find.text(strings.commonCancel));
    await tester.pumpAndSettle();

    expect(await dialog, isFalse);
  });

  testWidgets('the delete dialog asks once for a whole selection', (
    tester,
  ) async {
    late BuildContext context;
    await pumpApp(
      tester,
      Builder(
        builder: (context_) {
          context = context_;
          return const SizedBox.shrink();
        },
      ),
    );

    final dialog = confirmDeleteNetworks(context, [
      Network()..networkName = 'alpha',
      Network()..networkName = 'beta',
    ]);
    await tester.pumpAndSettle();

    // A wider selection is one question, in plural wording.
    expect(find.text(strings.networkDeleteSelectedTitle(2)), findsOneWidget);
    expect(find.text(strings.networkDeleteSelectedDescription), findsOneWidget);

    // It stays destructive, like the question that names one network.
    final confirm = find.widgetWithText(FilledButton, strings.commonDelete);
    final button = tester.widget<FilledButton>(confirm);
    final scheme = Theme.of(tester.element(confirm)).colorScheme;
    expect(button.style?.backgroundColor?.resolve({}), scheme.error);
    expect(button.style?.foregroundColor?.resolve({}), scheme.onError);

    await tester.tap(find.text(strings.commonCancel));
    await tester.pumpAndSettle();

    expect(await dialog, isFalse);
  });

  testWidgets('the TUN dialog explains the missing privileges', (tester) async {
    late BuildContext context;
    await pumpApp(
      tester,
      Builder(
        builder: (context_) {
          context = context_;
          return const SizedBox.shrink();
        },
      ),
    );

    final dialog = showTunPermissionWarningDialog(
      context,
      Network()..networkName = 'alpha',
      FakeBackend(),
      serviceSupported: false,
    );
    await tester.pumpAndSettle();

    expect(find.text(strings.networkPrivileges), findsOneWidget);
    expect(
      find.textContaining(
        Platform.isWindows
            ? strings.networkTunWindows('alpha').split('\n').first
            : strings.networkTunRoot('alpha').split('\n').first,
      ),
      findsOneWidget,
    );
    expect(find.text(strings.commonCancel), findsOneWidget);

    await tester.tap(find.text(strings.commonCancel));
    await tester.pumpAndSettle();
    await dialog;
  });

  testWidgets('the TUN dialog offers settings and a restart when it can', (
    tester,
  ) async {
    late BuildContext context;
    await pumpApp(
      tester,
      Builder(
        builder: (context_) {
          context = context_;
          return const SizedBox.shrink();
        },
      ),
    );

    final dialog = showTunPermissionWarningDialog(
      context,
      Network()..networkName = 'alpha',
      _ElevatingBackend(),
      serviceSupported: true,
    );
    await tester.pumpAndSettle();

    expect(find.text(strings.navSettings), findsOneWidget);
    expect(find.byTooltip(strings.networkRestart).evaluate(), isEmpty);
    expect(find.text(strings.networkRestart), findsOneWidget);

    await tester.tap(find.text(strings.commonCancel));
    await tester.pumpAndSettle();
    await dialog;
  });

  testWidgets('empty state shows drop hint when native drop is supported', (
    tester,
  ) async {
    await tester.runAsync(() => seedWith({}));
    await pumpList(tester, size: const Size(400, 780));

    expect(
      find.text(
        isConfigDropSupported
            ? strings.networkEmptyDropDescription
            : strings.networkEmptyDescription,
      ),
      findsOneWidget,
    );
  });

  testWidgets('drag enter and exit toggle the drop overlay without rebuilds', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    final controller = await pumpList(tester, size: const Size(400, 780));
    final scaffold = find.descendant(
      of: find.byType(NetworksPage),
      matching: find.byType(Scaffold),
    );
    final list = find.byType(NetworkCardList);
    final page = tester.widget(scaffold);
    final cardList = tester.widget(list);

    final target = tester.widget<DropTarget>(find.byType(DropTarget));
    expect(target.enable, isTrue);
    expect(find.text(strings.networkDropTitle), findsNothing);
    target.onDragEntered?.call(
      DropEventDetails(localPosition: Offset.zero, globalPosition: Offset.zero),
    );
    await tester.pumpAndSettle();

    expect(controller.draggingConfig.value, isTrue);
    expect(find.text(strings.networkDropTitle), findsOneWidget);
    expect(find.text(strings.networkDropDescription), findsOneWidget);
    expect(find.text('.toml'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(NetworkDropOverlay),
        matching: find.byType(M3EContainer),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Opacity>(
            find.descendant(
              of: find.byType(NetworkDropOverlay),
              matching: find.byType(Opacity),
            ),
          )
          .opacity,
      1,
    );
    expect(identical(tester.widget(scaffold), page), isTrue);
    expect(identical(tester.widget(list), cardList), isTrue);

    target.onDragExited?.call(
      DropEventDetails(localPosition: Offset.zero, globalPosition: Offset.zero),
    );
    await tester.pumpAndSettle();

    expect(controller.draggingConfig.value, isFalse);
    expect(find.text(strings.networkDropTitle), findsNothing);
    expect(identical(tester.widget(scaffold), page), isTrue);
    expect(identical(tester.widget(list), cardList), isTrue);
  });

  testWidgets('dropping a config file imports it on narrow and wide layouts', (
    tester,
  ) async {
    final tempDir = Directory.systemTemp.createTempSync('yukari_drop_page_');
    addTearDown(() => tempDir.deleteSync(recursive: true));
    final file = File(p.join(tempDir.path, 'gamma.toml'))
      ..writeAsStringSync('[network_identity]\nnetwork_name = "gamma"\n');

    Future<void> dropFiles(
      DropTarget target,
      List<String> paths, {
      bool Function()? done,
    }) => tester.runAsync(() async {
      target.onDragDone?.call(
        DropDoneDetails(
          files: [for (final path in paths) DropItemFile(path)],
          localPosition: Offset.zero,
          globalPosition: Offset.zero,
        ),
      );
      for (
        var turn = 0;
        turn < 100 && !(done?.call() ?? false) && messages.isEmpty;
        turn++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await saved.settled();
    });

    await tester.runAsync(seedNetworks);
    final controller = await pumpList(tester, size: const Size(400, 780));
    final target = tester.widget<DropTarget>(find.byType(DropTarget));
    target.onDragEntered?.call(
      DropEventDetails(localPosition: Offset.zero, globalPosition: Offset.zero),
    );
    await tester.pumpAndSettle();

    await dropFiles(
      target,
      [file.path],
      done: () =>
          saved.networks.value.values.any((n) => n.networkName == 'gamma'),
    );
    await tester.pumpAndSettle();

    expect(messages, isEmpty);
    expect(controller.draggingConfig.value, isFalse);
    expect(find.text('gamma'), findsOneWidget);

    // Dropping a non-.toml file reports an error message.
    final badFile = File(p.join(tempDir.path, 'notes.txt'))
      ..writeAsStringSync('hello');
    await dropFiles(target, [badFile.path]);
    expect(messages, [strings.controllerImportNotToml('notes.txt')]);
    messages.clear();

    final deltaFile = File(p.join(tempDir.path, 'delta.toml'))
      ..writeAsStringSync('[network_identity]\nnetwork_name = "delta"\n');
    await tester.runAsync(seedNetworks);
    final wideController = await pumpList(
      tester,
      size: const Size(1000, 800),
      settle: false,
    );
    await tester.runAsync(wideController.refresh);
    await pumpWide(tester);

    final wideTarget = tester.widget<DropTarget>(find.byType(DropTarget));
    wideTarget.onDragEntered?.call(
      DropEventDetails(localPosition: Offset.zero, globalPosition: Offset.zero),
    );
    await pumpWide(tester);

    await dropFiles(
      wideTarget,
      [deltaFile.path],
      done: () =>
          saved.networks.value.values.any((n) => n.networkName == 'delta'),
    );
    await pumpWide(tester);

    expect(messages, isEmpty);
    expect(wideController.draggingConfig.value, isFalse);
    expect(find.text('delta'), findsOneWidget);
  });

  testWidgets('inactive tab, modal route, or unmount clears drag safely', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    final controller = NetworkPageController(
      navigate: (route, id) => navigated.add(id == null ? route : '$route:$id'),
      showMessage: messages.add,
      confirmDelete: (_) async => true,
      showTunPermissionWarning: (_) async {},
      backend: FakeBackend(),
    );
    addTearDown(controller.dispose);
    controller.start();

    var enabled = true;
    var showPage = true;
    late StateSetter setHost;
    await pumpApp(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          setHost = setState;
          return SignalBuilder(
            builder: (context) {
              // Ancestor reads draggingConfig so a synchronous mutation during
              // DropTarget.didUpdateWidget would fail the build pass.
              controller.draggingConfig.value;
              return showPage
                  ? TickerMode(
                      enabled: enabled,
                      child: NetworksPage(controller: controller),
                    )
                  : const SizedBox.shrink();
            },
          );
        },
      ),
    );

    Future<void> sendDropEnter() async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'desktop_drop',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('entered', [100.0, 200.0]),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    expect(tester.widget<DropTarget>(find.byType(DropTarget)).enable, isTrue);
    await sendDropEnter();
    expect(controller.draggingConfig.value, isTrue);

    setHost(() => enabled = false);
    await tester.pumpAndSettle();

    expect(tester.widget<DropTarget>(find.byType(DropTarget)).enable, isFalse);
    expect(controller.draggingConfig.value, isFalse);

    setHost(() => enabled = true);
    await tester.pumpAndSettle();
    expect(tester.widget<DropTarget>(find.byType(DropTarget)).enable, isTrue);
    await sendDropEnter();
    expect(controller.draggingConfig.value, isTrue);

    showDialog<void>(
      context: tester.element(find.byType(NetworksPage)),
      builder: (_) => const AlertDialog(title: Text('Modal')),
    );
    await tester.pumpAndSettle();

    expect(tester.widget<DropTarget>(find.byType(DropTarget)).enable, isFalse);
    expect(controller.draggingConfig.value, isFalse);

    Navigator.of(tester.element(find.byType(AlertDialog))).pop();
    await tester.pumpAndSettle();
    await sendDropEnter();
    expect(controller.draggingConfig.value, isTrue);

    // Unmounting mid-drag also clears draggingConfig without throwing.
    setHost(() => showPage = false);
    await tester.pumpAndSettle();
    expect(controller.draggingConfig.value, isFalse);
  });

  testWidgets(
    'wide pane enters running editor from instance page and guards pending changes on back',
    (tester) async {
      await tester.runAsync(seedNetworks);
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late NetworkPageController controller;
      controller = NetworkPageController(
        navigate: (route, id) =>
            navigated.add(id == null ? route : '$route:$id'),
        showMessage: messages.add,
        confirmDelete: (_) async => true,
        showTunPermissionWarning: (_) async {},
        backend: FakeBackend(
          collected: () => {
            'n1': {'running': true},
          },
        ),
        isWide: () => true,
        pendingChanges: () =>
            hasPendingChanges(paneGuardKey(controller.selectedId.value ?? '')),
        confirmDiscardPendingDialog: () => confirmDiscardPendingChanges(
          tester.element(find.byType(NetworksPage)),
        ),
      );
      addTearDown(controller.dispose);
      controller.start();
      await pumpApp(
        tester,
        NetworksPage(controller: controller),
        settle: false,
      );
      await tester.runAsync(controller.refresh);
      await pumpWide(tester);

      expect(find.byType(NetworkInstancePage), findsOneWidget);
      expect(find.byType(NetworkEditorPage), findsNothing);

      // Tap Edit on the NetworkInstancePage app bar.
      await tester.tap(find.byTooltip(strings.commonEdit));
      await pumpWide(tester);

      expect(find.byType(NetworkEditorPage), findsOneWidget);
      expect(find.byType(NetworkInstancePage), findsNothing);

      // Edit a hot-patchable field so pending changes exist.
      await tester.enterText(
        find.widgetWithText(TextFormField, strings.networkHostname),
        'edited-host',
      );
      await pumpWide(tester);
      expect(find.text(strings.networkApply), findsOneWidget);

      // Tapping Back asks to discard unapplied changes.
      await tester.tap(find.byType(BackButton));
      await pumpWide(tester);

      expect(find.text(strings.networkDiscardPendingTitle), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(strings.networkDiscard),
        ),
      );
      await pumpWide(tester);

      expect(find.byType(NetworkInstancePage), findsOneWidget);
      expect(find.byType(NetworkEditorPage), findsNothing);
    },
  );

  testWidgets(
    'peer traffic, latency, and event polls trigger zero NetworkCardList rebuilds',
    (tester) async {
      await tester.runAsync(seedNetworks);
      var rxBytes = 100;
      var txBytes = 200;
      var latencyUs = '5000';
      var events = const <String>[];
      String? errorMsg;

      final controller = await pumpList(
        tester,
        size: const Size(400, 780),
        backend: FakeBackend(
          collected: () => {
            'n1': {
              'running': true,
              'error_msg': ?errorMsg,
              'events': events,
              'my_node_info': {'peer_id': 1, 'hostname': 'me'},
              'peer_route_pairs': [
                {
                  'route': {
                    'peer_id': 2,
                    'hostname': 'peer-b',
                    'next_hop_peer_id': 2,
                  },
                  'peer': {
                    'conns': [
                      {
                        'tunnel': {'tunnel_type': 'tcp'},
                        'stats': {
                          'rx_bytes': rxBytes,
                          'tx_bytes': txBytes,
                          'latency_us': latencyUs,
                        },
                      },
                    ],
                  },
                },
              ],
            },
          },
        ),
      );
      await tester.runAsync(controller.refresh);
      await tester.pumpAndSettle();

      var cardsEmits = 0;
      var selectableEmits = 0;
      final stopCards = effect(() {
        controller.cards.value;
        cardsEmits++;
      });
      final stopSelectable = effect(() {
        controller.selectableIds.value;
        selectableEmits++;
      });
      addTearDown(() {
        stopCards();
        stopSelectable();
      });
      cardsEmits = 0;
      selectableEmits = 0;

      final cardsBefore = controller.cards.peek();
      final selectableBefore = controller.selectableIds.peek();
      final listBefore = tester.widget<NetworkCardList>(
        find.byType(NetworkCardList),
      );
      final cardBefore = tester.widget<NetworkCard>(
        find.widgetWithText(NetworkCard, 'alpha'),
      );

      rxBytes = 9999;
      txBytes = 8888;
      latencyUs = '42000';
      events = const [
        '{"time":"2024-01-01T00:00:02Z","event":{"PeerAdded":"2"}}',
      ];
      await tester.runAsync(controller.refresh);
      await tester.pump();

      expect(cardsEmits, 0);
      expect(selectableEmits, 0);
      expect(identical(controller.cards.peek(), cardsBefore), isTrue);
      expect(
        identical(controller.selectableIds.peek(), selectableBefore),
        isTrue,
      );
      expect(
        identical(
          tester.widget<NetworkCardList>(find.byType(NetworkCardList)),
          listBefore,
        ),
        isTrue,
      );
      expect(
        identical(
          tester.widget<NetworkCard>(find.widgetWithText(NetworkCard, 'alpha')),
          cardBefore,
        ),
        isTrue,
      );

      // A real status/error change still updates the card and list.
      errorMsg = 'tun failed';
      await tester.runAsync(controller.refresh);
      await tester.pump();

      expect(cardsEmits, 1);
      expect(selectableEmits, 0);
      expect(controller.cards.peek().first.status, InstanceStatus.failed);
      expect(controller.cards.peek().first.errorMessage, 'tun failed');
      expect(find.text(strings.cardFailed), findsOneWidget);
    },
  );
}

/// A backend that can elevate, as Windows can.
class _ElevatingBackend extends FakeBackend {
  @override
  bool get canElevate => true;
}
