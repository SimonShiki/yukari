import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yukari/widgets/choice_group/choice_group.dart';

void main() {
  const labels = ['Easy', 'Balanced', 'Fast'];

  Future<void> pump(
    WidgetTester tester, {
    double width = 300,
    int selectedIndex = 0,
    ValueChanged<int>? onSelected,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: ChoiceGroup(
              labels: labels,
              selectedIndex: selectedIndex,
              onSelected: onSelected ?? (_) {},
              semanticLabel: 'Density',
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets(
    'treats only the selected choice as active and exposes button semantics',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final reported = <int>[];
      await pump(tester, selectedIndex: 1, onSelected: reported.add);

      for (final label in labels) {
        final node = tester.getSemantics(find.text(label).first);
        expect(node.flagsCollection.isButton, isTrue);
        expect(node.label, label);
      }

      await tester.tap(find.text(labels[1]).first);
      await tester.pump();
      expect(reported, isEmpty);

      await tester.tap(find.text(labels[0]).first);
      await tester.pump();
      expect(reported, [0]);

      await tester.tap(find.text(labels[2]).first);
      await tester.pump();
      expect(reported, [0, 2]);
      semantics.dispose();
    },
  );

  testWidgets('reports the tapped choice', (tester) async {
    final reported = <int>[];
    await pump(tester, selectedIndex: 0, onSelected: reported.add);

    await tester.tap(find.text(labels[0]).first);
    await tester.pump();
    expect(reported, isEmpty);

    await tester.tap(find.text(labels[2]).first);
    await tester.pump();

    expect(reported, [2]);
  });
}
