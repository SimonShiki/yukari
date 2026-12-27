import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yukari/widgets/duration_picker/lease_duration_picker.dart';

import '../pages/network_test_support.dart';

void main() {
  useDeterministicCursor();

  testWidgets(
    'selects presets, switches custom units, and enforces 3650-day cap',
    (tester) async {
      Duration? latest = const Duration(hours: 24);
      final formKey = GlobalKey<FormState>();

      await pumpApp(
        tester,
        Scaffold(
          body: Form(
            key: formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: LeaseDurationPicker(
              title: 'Validity',
              label1h: '1h',
              label24h: '24h',
              label7d: '7d',
              onChanged: (value) => latest = value,
            ),
          ),
        ),
      );

      expect(find.text('Validity'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);

      await tester.tap(find.text('1h').first);
      await tester.pumpAndSettle();
      expect(latest, const Duration(hours: 1));

      await tester.tap(find.text('7d').first);
      await tester.pumpAndSettle();
      expect(latest, const Duration(days: 7));

      await tester.tap(find.text(strings.credentialRenewCustom).first);
      await tester.pumpAndSettle();
      expect(latest, const Duration(hours: 12));

      await tester.enterText(find.byType(TextFormField), '45');
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.credentialRenewUnitMinutes).first);
      await tester.pumpAndSettle();
      expect(latest, const Duration(minutes: 45));

      await tester.tap(find.text(strings.credentialRenewUnitDays).first);
      await tester.pumpAndSettle();
      expect(latest, const Duration(days: 45));

      await tester.enterText(find.byType(TextFormField), '3651');
      await tester.pumpAndSettle();
      expect(latest, isNull);
      expect(formKey.currentState!.validate(), isFalse);
      expect(
        find.text(
          strings.validationRange(
            strings.credentialRenewCustomAmount,
            '1',
            '3650',
          ),
        ),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextFormField), '3650');
      await tester.pumpAndSettle();
      expect(latest, const Duration(days: 3650));
      expect(formKey.currentState!.validate(), isTrue);
    },
  );
}
