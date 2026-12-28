import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals.dart';
import 'package:yukari/l10n/l10n.dart';
import 'package:yukari/widgets/navigation/app_shell.dart';

import 'app_shell_support.dart';

void main() {
  final List<Widget> pages = shellPages();

  testWidgets('a swipe slides to the next page', (tester) async {
    await pumpShell(tester, pages);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
    );
    await gesture.moveBy(const Offset(-300, 0));
    await tester.pump();

    expect(pageOf(tester), inExclusiveRange(0.5, 1.0));
    expectSliding(tester);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(pageOf(tester), 1.0);
    expect(
      viewportOf(tester),
      tester.getRect(find.byKey(const ValueKey('page-1'))),
    );
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(mountedPage(0), findsOneWidget);
  });

  testWidgets('tapping a destination slides to its page', (tester) async {
    await pumpShell(tester, pages);

    await tester.tap(find.text('Networks'));
    await tester.pump();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );

    await tester.pump(const Duration(milliseconds: 100));
    expect(pageOf(tester), inExclusiveRange(0.0, 1.0));
    expectSliding(tester);

    await tester.pumpAndSettle();
    expect(pageOf(tester), 1.0);
    expect(mountedPage(0), findsOneWidget, reason: 'tap: page0 mounted');
  });

  testWidgets('an external page change slides without selecting its pages', (
    tester,
  ) async {
    final selected = <int>[];
    final host = await pumpShell(tester, pages, onSelected: selected.add);

    host.goTo(3);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(pageOf(tester), inExclusiveRange(0.0, 3.0));
    expectSliding(tester);

    await tester.pumpAndSettle();
    expect(pageOf(tester), 3.0);
    expect(
      viewportOf(tester),
      tester.getRect(find.byKey(const ValueKey('page-3'))),
    );
    expect(selected, isEmpty);
  });

  testWidgets('turning transitions off stops the swipe and jumps switches', (
    tester,
  ) async {
    final transitions = signal(false);
    addTearDown(transitions.dispose);
    final host = await pumpShell(tester, pages, transitions: transitions);

    await tester.drag(find.byType(PageView), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(pageOf(tester), 0.0);

    await tester.tap(find.text('Networks'));
    await tester.pump();
    expect(pageOf(tester), 1.0);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );

    host.goTo(3);
    await tester.pump();
    expect(pageOf(tester), 3.0);
    expect(
      viewportOf(tester),
      tester.getRect(find.byKey(const ValueKey('page-3'))),
    );

    // Turning transitions back on applies to the next gesture immediately.
    transitions.value = true;
    await tester.pump();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
    );
    await gesture.moveBy(const Offset(300, 0));
    await tester.pump();
    expect(pageOf(tester), inExclusiveRange(2.0, 3.0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(pageOf(tester), 2.0);
  });

  testWidgets('bottom bar slides out and back instead of disappearing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final transitions = signal(true);
    final showBar = ValueNotifier(true);
    addTearDown(transitions.dispose);
    addTearDown(showBar.dispose);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: ValueListenableBuilder<bool>(
          valueListenable: showBar,
          builder: (context, visible, _) => AppShell(
            currentIndex: 0,
            pages: [
              for (var i = 0; i < 4; i++)
                Scaffold(
                  key: ValueKey('page-$i'),
                  floatingActionButton: ShellFabTransition(
                    child: FloatingActionButton(
                      key: ValueKey('fab-$i'),
                      onPressed: () {},
                      child: const Icon(Icons.add),
                    ),
                  ),
                  body: Center(child: Text('Page $i')),
                ),
            ],
            transitions: transitions,
            showBottomBar: visible,
            onDestinationSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final barRectShown = tester.getRect(find.byType(NavigationBar));
    final fabRectShown = tester.getRect(find.byKey(const ValueKey('fab-0')));

    showBar.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(NavigationBar), findsOneWidget);
    final barRectHiding = tester.getRect(find.byType(NavigationBar));
    final fabRectHiding = tester.getRect(find.byKey(const ValueKey('fab-0')));
    expect(barRectHiding.top, greaterThan(barRectShown.top));
    expect(fabRectHiding.center.dy, closeTo(fabRectShown.center.dy, 0.5));

    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);

    // Frame 0 of showing mounts the bar immediately and animates it back up.
    showBar.value = true;
    await tester.pump();
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester.getRect(find.byType(NavigationBar)).top,
      greaterThan(barRectShown.top),
    );

    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(NavigationBar)), barRectShown);
    expect(
      tester.getRect(find.byKey(const ValueKey('fab-0'))).center.dy,
      closeTo(fabRectShown.center.dy, 0.5),
    );
  });

  testWidgets('disableAnimations hides and shows bottom bar immediately', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final transitions = signal(true);
    final showBar = ValueNotifier(true);
    addTearDown(transitions.dispose);
    addTearDown(showBar.dispose);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: ValueListenableBuilder<bool>(
          valueListenable: showBar,
          builder: (context, visible, _) => AppShell(
            currentIndex: 0,
            pages: pages,
            transitions: transitions,
            showBottomBar: visible,
            onDestinationSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);

    showBar.value = false;
    await tester.pump();
    expect(find.byType(NavigationBar), findsNothing);

    showBar.value = true;
    await tester.pump();
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
