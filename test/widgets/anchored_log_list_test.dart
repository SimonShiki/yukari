import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari/l10n/l10n.dart';
import 'package:yukari/widgets/log_view/anchored_log_list.dart';
import 'package:yukari/widgets/log_view/log_view_parts.dart';

typedef _LogItem = ({int seq, double height});

void main() {
  final strings = lookupAppLocalizations(const Locale('en'));

  ScrollPosition scrollPosition(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        ),
      )
      .position;

  double fabScale(WidgetTester tester) => tester
      .widget<AnimatedScale>(
        find.descendant(
          of: find.byType(BackToTopFab),
          matching: find.byType(AnimatedScale),
        ),
      )
      .scale;

  List<_LogItem> rangeDesc(int newest, int oldest, {double height = 60}) => [
    for (var seq = newest; seq >= oldest; seq--) (seq: seq, height: height),
  ];

  Future<Signal<List<_LogItem>>> pumpList(
    WidgetTester tester,
    List<_LogItem> initial, {
    Size size = const Size(400, 400),
    double topPadding = 0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final items = signal<List<_LogItem>>(initial);
    addTearDown(items.dispose);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SignalBuilder(
            builder: (context) => AnchoredLogList<_LogItem, int>(
              items: items.value,
              keyOf: (item) => item.seq,
              topPadding: topPadding,
              empty: const Text('empty-logs'),
              itemBuilder: (context, item, index, totalCount, key) => SizedBox(
                key: key,
                height: item.height,
                child: Text('row-${item.seq}'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return items;
  }

  testWidgets('follows newest entries automatically while at the top', (
    tester,
  ) async {
    final items = await pumpList(tester, rangeDesc(20, 1));
    expect(find.text('row-20'), findsOneWidget);
    expect(scrollPosition(tester).pixels, 0);

    items.value = [
      (seq: 22, height: 60),
      (seq: 21, height: 80),
      ...items.peek(),
    ];
    await tester.pumpAndSettle();

    expect(find.text('row-22'), findsOneWidget);
    expect(find.text('row-21'), findsOneWidget);
    expect(
      tester.getRect(find.text('row-22')).top,
      lessThan(tester.getRect(find.text('row-21')).top),
    );
    final pos = scrollPosition(tester);
    expect(pos.pixels, pos.minScrollExtent);
  });

  testWidgets(
    'keeps the viewed viewport still when new entries arrive while scrolled down',
    (tester) async {
      final items = await pumpList(tester, rangeDesc(30, 1));

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      final viewed = find.text('row-20');
      expect(viewed, findsOneWidget);
      final before = tester.getRect(viewed);

      items.value = [
        (seq: 32, height: 90),
        (seq: 31, height: 50),
        ...items.peek(),
      ];
      await tester.pumpAndSettle();

      expect(tester.getRect(viewed), before);
      expect(find.text('row-32'), findsNothing);
    },
  );

  testWidgets('falls back to the newest entry when the anchor is evicted', (
    tester,
  ) async {
    final items = await pumpList(tester, rangeDesc(30, 1));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('row-30'), findsNothing);
    expect(fabScale(tester), 1);

    // Replace the list without seq 30 (the anchored entry).
    items.value = rangeDesc(50, 31);
    await tester.pumpAndSettle();

    expect(find.text('row-50'), findsOneWidget);
    final pos = scrollPosition(tester);
    expect(pos.pixels, pos.minScrollExtent);
    expect(fabScale(tester), 0);
  });

  testWidgets('resets anchor and hides back-to-top FAB when emptied', (
    tester,
  ) async {
    final items = await pumpList(tester, rangeDesc(30, 1));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(fabScale(tester), 1);

    items.value = const [];
    await tester.pumpAndSettle();
    expect(find.text('empty-logs'), findsOneWidget);
    expect(find.byType(BackToTopFab), findsNothing);

    items.value = rangeDesc(40, 35);
    await tester.pumpAndSettle();
    expect(find.text('row-40'), findsOneWidget);
    expect(fabScale(tester), 0);
    expect(scrollPosition(tester).pixels, 0);
  });

  testWidgets(
    'toggles back-to-top FAB past one viewport and lands at exact top for variable heights',
    (tester) async {
      final initial = [
        for (var seq = 30; seq >= 1; seq--)
          (seq: seq, height: seq.isEven ? 96.0 : 48.0),
      ];
      final items = await pumpList(tester, initial);
      expect(fabScale(tester), 0);

      // Drag less than one viewport (400px): FAB remains hidden.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -250));
      await tester.pumpAndSettle();
      expect(fabScale(tester), 0);

      // Drag past one viewport: FAB becomes visible.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(fabScale(tester), 1);

      items.value = [
        (seq: 32, height: 110),
        (seq: 31, height: 42),
        ...items.peek(),
      ];
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip(strings.logBackToTop));
      await tester.pumpAndSettle();

      expect(find.text('row-32'), findsOneWidget);
      expect(
        tester.getRect(find.text('row-32')).top,
        lessThan(tester.getRect(find.text('row-31')).top),
      );
      final pos = scrollPosition(tester);
      expect(pos.pixels, pos.minScrollExtent);
      expect(fabScale(tester), 0);
    },
  );

  testWidgets('cancels back-to-top snap when the user takes over scrolling', (
    tester,
  ) async {
    final items = await pumpList(tester, rangeDesc(40, 1));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    items.value = [(seq: 41, height: 60), ...items.peek()];
    await tester.pumpAndSettle();
    expect(fabScale(tester), 1);

    await tester.tap(find.byTooltip(strings.logBackToTop));
    await tester.pump(const Duration(milliseconds: 50));

    // Take over scrolling while the back-to-top animation is still running.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -120));
    await tester.pumpAndSettle();

    final pos = scrollPosition(tester);
    expect(pos.pixels, greaterThan(pos.minScrollExtent));
    expect(find.text('row-41'), findsNothing);
  });

  testWidgets(
    'follows newest entries at top and expands downward with nonzero topPadding',
    (tester) async {
      final items = await pumpList(tester, rangeDesc(20, 1), topPadding: 4);
      expect(scrollPosition(tester).pixels, -4);
      expect(tester.getRect(find.text('row-20')).top, 4);

      items.value = [(seq: 21, height: 60), ...items.peek()];
      await tester.pumpAndSettle();

      expect(find.text('row-21'), findsOneWidget);
      expect(tester.getRect(find.text('row-21')).top, 4);
      expect(scrollPosition(tester).pixels, scrollPosition(tester).minScrollExtent);

      // Expanding the newest row keeps its top edge pinned (grows downward).
      final topBefore = tester.getRect(find.text('row-21')).top;
      items.value = [(seq: 21, height: 140), ...items.peek().sublist(1)];
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('row-21')).top, topBefore);

      // Back-to-top keeps _atTop true so subsequent entries still follow.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      items.value = [(seq: 22, height: 60), ...items.peek()];
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(strings.logBackToTop));
      await tester.pumpAndSettle();
      items.value = [(seq: 23, height: 60), ...items.peek()];
      await tester.pumpAndSettle();
      expect(find.text('row-23'), findsOneWidget);
      expect(tester.getRect(find.text('row-23')).top, 4);
    },
  );

  testWidgets(
    're-anchors on newest entry when scrolling back to top manually',
    (tester) async {
      final items = await pumpList(tester, rangeDesc(20, 1), topPadding: 4);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();

      items.value = [(seq: 21, height: 60), ...items.peek()];
      await tester.pumpAndSettle();
      expect(find.text('row-21'), findsNothing);

      // Scroll manually back to the top; row-21 moves into the forward sliver.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(find.text('row-21'), findsOneWidget);
      final topBefore = tester.getRect(find.text('row-21')).top;
      items.value = [(seq: 21, height: 140), ...items.peek().sublist(1)];
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('row-21')).top, topBefore);
    },
  );
}
