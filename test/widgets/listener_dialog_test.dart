import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yukari/l10n/l10n.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari/pages/networks/widgets/listener_dialog.dart';
import 'package:yukari/widgets/context_menu/m3e_menu_panel.dart';
import 'package:yukari/widgets/select_item/select_item.dart';

void main() {
  testWidgets('picks the listener protocol and saves it', (tester) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () async {
                  result = await showListenerDialog(context);
                },
                child: const Text('add'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    expect(find.text('Add Listener'), findsOneWidget);

    final select = find.byType(SelectItem<NodeProtocol>);
    expect(select, findsOneWidget);
    // The protocol picker sits on its own field surface, like host and port.
    final colors = Theme.of(tester.element(select)).colorScheme;
    expect(
      find.ancestor(
        of: select,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Material && widget.color == colors.surfaceContainer,
        ),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Protocol'));
    await tester.pumpAndSettle();
    expect(find.byType(M3EMenuPanel), findsOneWidget);
    await tester.tap(find.text('UDP'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: select, matching: find.text('UDP')),
      findsOneWidget,
    );

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(result, 'udp://0.0.0.0:11010');
  });

  testWidgets('pre-fills defaultPort and blocks conflicting listeners', (
    tester,
  ) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () async {
                  result = await showListenerDialog(
                    context,
                    defaultPort: 11012,
                    conflictCheck: (uri) =>
                        uri == 'tcp://0.0.0.0:11012' ? 'Port conflict' : null,
                  );
                },
                child: const Text('add'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    expect(find.text('11012'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Port conflict'), findsOneWidget);
    expect(result, isNull);

    await tester.tap(find.text('Protocol'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('UDP'));
    await tester.pumpAndSettle();
    expect(find.text('Port conflict'), findsNothing);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(result, 'udp://0.0.0.0:11012');
  });

  testWidgets('toggles dynamic port assignment and restores previous port', (
    tester,
  ) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () async {
                  result = await showListenerDialog(
                    context,
                    defaultPort: 11015,
                  );
                },
                child: const Text('add'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    expect(find.text('Dynamically assign port'), findsOneWidget);
    expect(find.text('11015'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('0'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('11015'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(result, 'tcp://0.0.0.0:0');
  });

  testWidgets('editing a port 0 listener starts with dynamic port enabled', (
    tester,
  ) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () async {
                  result = await showListenerDialog(
                    context,
                    listener: 'udp://0.0.0.0:0',
                  );
                },
                child: const Text('edit'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('edit'));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(result, 'udp://0.0.0.0:0');
  });

  testWidgets('mapped listener mode hides dynamic port and rejects 0', (
    tester,
  ) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () async {
                  result = await showListenerDialog(
                    context,
                    allowDynamicPort: false,
                  );
                },
                child: const Text('add'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNothing);

    final portField = find.widgetWithText(TextFormField, '11010');
    await tester.enterText(portField, '0');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.text('Port must be a number between 1 and 65535'),
      findsOneWidget,
    );
    expect(result, isNull);
  });
}
