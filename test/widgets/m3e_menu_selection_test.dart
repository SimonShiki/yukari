import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3e_core/m3e_core.dart' hide M3EMenuAnchor;
import 'package:material_ui/material_ui.dart';
import 'package:yukari/l10n/l10n.dart';
import 'package:yukari/widgets/context_menu/m3e_context_menu.dart';
import 'package:yukari/widgets/context_menu/m3e_menu_anchor.dart';
import 'package:yukari/widgets/context_menu/m3e_menu_panel.dart';

void main() {
  var picked = '';

  /// Two selection entries: no icons, the first one currently selected.
  List<M3EMenuAction> selectionActions() => [
    M3EMenuAction(
      label: 'System',
      selected: true,
      onPressed: () => picked = 'system',
    ),
    M3EMenuAction(label: 'Dark', onPressed: () => picked = 'dark'),
  ];

  /// Pumps the menu, then opens it from its overflow button.
  Future<void> pumpSelectionMenu(
    WidgetTester tester, {
    List<M3EMenuAction>? actions,
  }) async {
    picked = '';
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate],
        home: Scaffold(
          body: M3EContextMenu(
            tooltip: 'More',
            actions: actions ?? selectionActions(),
            builder: (context, button) => SizedBox(
              height: 56,
              child: Row(children: [const Spacer(), button]),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
  }

  /// The background painted by the segmented item at [index].
  Color? itemColor(WidgetTester tester, int index) {
    final item = find.byWidgetPredicate(
      (w) => w is M3ESegmentedItem && w.index == index,
    );
    final container = find
        .descendant(of: item, matching: find.byType(Container))
        .first;
    return (tester.widget<Container>(container).decoration as BoxDecoration?)
        ?.color;
  }

  testWidgets('selection distinguishes the selected entry and closes on pick', (
    tester,
  ) async {
    await pumpSelectionMenu(tester);

    final selectedItem = find.byWidgetPredicate(
      (w) => w is M3ESegmentedItem && w.isSelected,
    );
    expect(selectedItem, findsOneWidget);
    expect(
      find.descendant(of: selectedItem, matching: find.text('System')),
      findsOneWidget,
    );
    expect(itemColor(tester, 0), isNot(itemColor(tester, 1)));

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(picked, 'dark');
    expect(find.text('Dark'), findsNothing);
  });

  testWidgets('disabled selection entries stay flat and inert', (tester) async {
    await pumpSelectionMenu(
      tester,
      actions: [
        const M3EMenuAction(label: 'System', selected: true),
        M3EMenuAction(label: 'Dark', onPressed: () => picked = 'dark'),
      ],
    );

    expect(itemColor(tester, 0), Colors.transparent);
    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();
    expect(picked, isEmpty);
    expect(find.text('System'), findsOneWidget);
  });

  testWidgets(
    'hovering the selected entry keeps its selection and stays clickable',
    (tester) async {
      await pumpSelectionMenu(tester);

      final beforeColor = itemColor(tester, 0);
      final selected = find.byWidgetPredicate(
        (w) => w is M3ESegmentedItem && w.isSelected,
      );

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(selected));
      await tester.pumpAndSettle();

      expect(itemColor(tester, 0), beforeColor);
      expect(itemColor(tester, 0), isNot(itemColor(tester, 1)));

      await tester.tap(selected);
      await tester.pumpAndSettle();
      expect(picked, 'system');
      expect(find.byType(M3EMenuPanel), findsNothing);
    },
  );

  testWidgets(
    'multi-group M3EMenuPanel renders separate elevated cards and selects per group',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var selected = '';
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [AppLocalizations.delegate],
          home: Scaffold(
            body: M3EMenuPanel(
              groups: [
                [
                  M3EMenuAction(
                    label: 'Name',
                    selected: true,
                    onPressed: () => selected = 'name',
                  ),
                  M3EMenuAction(
                    label: 'Package',
                    onPressed: () => selected = 'package',
                  ),
                ],
                [
                  M3EMenuAction(
                    label: 'Ascending',
                    selected: true,
                    onPressed: () => selected = 'asc',
                  ),
                  M3EMenuAction(
                    label: 'Descending',
                    onPressed: () => selected = 'desc',
                  ),
                ],
              ],
              onSelected: (action) => action.onPressed?.call(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byWidgetPredicate((w) => w is Material && w.elevation == 3),
        findsNWidgets(2),
      );
      expect(find.byType(M3ESegmentedColumn), findsNWidgets(2));
      expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));

      await tester.tap(find.text('Descending'));
      expect(selected, 'desc');
    },
  );

  testWidgets(
    'closeOnSelect false keeps M3EMenuAnchor open and updates selection',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var keepOpenSelected = false;
      var closed = false;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [AppLocalizations.delegate],
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => M3EMenuAnchor(
                actions: [
                  M3EMenuAction(
                    label: 'Stay open',
                    selected: keepOpenSelected,
                    closeOnSelect: false,
                    onPressed: () =>
                        setState(() => keepOpenSelected = !keepOpenSelected),
                  ),
                  M3EMenuAction(
                    label: 'Close now',
                    onPressed: () => closed = true,
                  ),
                ],
                childBuilder: (context, menu) => IconButton(
                  tooltip: 'Open',
                  onPressed: () =>
                      menu.openAt(const Rect.fromLTWH(0, 0, 48, 48)),
                  icon: const Icon(Icons.filter_list),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byTooltip('Open'));
      await tester.pumpAndSettle();
      expect(find.byType(M3EMenuPanel), findsOneWidget);

      await tester.tap(find.text('Stay open'));
      await tester.pumpAndSettle();
      expect(keepOpenSelected, isTrue);
      expect(find.byType(M3EMenuPanel), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(M3EMenuPanel),
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Close now'));
      await tester.pumpAndSettle();
      expect(closed, isTrue);
      expect(find.byType(M3EMenuPanel), findsNothing);
    },
  );

  testWidgets('maxLines null allows wrapping without ellipsis truncation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const longMessage =
        'No categories or tags yet. Edit a bookmark to add them.';
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate],
        home: Scaffold(
          body: M3EMenuPanel(
            actions: const [M3EMenuAction(label: longMessage, maxLines: null)],
            onSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final text = tester.widget<Text>(find.text(longMessage));
    expect(text.maxLines, isNull);
    expect(text.overflow, isNull);
    expect(tester.takeException(), isNull);
  });
}
