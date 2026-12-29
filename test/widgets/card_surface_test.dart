import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yukari/widgets/card_surface/card_surface.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(child: SizedBox(width: 300, child: child)),
      ),
    ),
  );

  testWidgets('renders its child content', (tester) async {
    await pump(tester, const CardSurface(child: Text('content')));

    expect(find.text('content'), findsOneWidget);
  });

  testWidgets('a card with nothing to open has no ink surface', (tester) async {
    await pump(tester, const CardSurface(child: Text('content')));

    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('a tapping card reports the tap', (tester) async {
    var taps = 0;
    await pump(
      tester,
      CardSurface(onTap: () => taps++, child: const Text('content')),
    );

    await tester.tap(find.byType(CardSurface));
    expect(taps, 1);
  });
}
