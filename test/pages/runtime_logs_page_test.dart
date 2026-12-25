import 'package:flutter_test/flutter_test.dart';
import 'package:m3e_core/m3e_core.dart' show M3EBottomSheet;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:signals/signals.dart';
import 'package:yukari/controllers/settings/runtime_logs_controller.dart';
import 'package:yukari/l10n/l10n.dart';
import 'package:yukari/pages/settings/runtime_logs_page.dart';
import 'package:yukari/pages/settings/widgets/runtime_log_row.dart';
import 'package:yukari/signals/settings.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/models.dart';

import '../fake_autostart.dart';
import '../fake_backend.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await initSettings(autostart: FakeAutostart());
  });

  testWidgets(
    'renders banners, search, count chips, expandable rows, settings sheet, overflow menu, and export',
    (tester) async {
      final backend = FakeBackend();
      final level = signal(RuntimeLogLevel.off);
      String? exported;
      String? copied;
      final controller = RuntimeLogsController(
        showMessage: (_) {},
        backend: signal<NetworkBackend>(backend),
        logLevel: level,
        maxEntries: settings.behavior.maxRuntimeLogs,
        pollInterval: signal(const Duration(hours: 1)),
        copyText: (text) async => copied = text,
        saveFile: (name, content, {required mimeType, dialogTitle}) async {
          exported = content;
          return true;
        },
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [AppLocalizations.delegate],
          home: RuntimeLogsPage(controller: controller),
        ),
      );
      await tester.pump();

      expect(
        find.text('Runtime logging is off. Enable it to start recording.'),
        findsOneWidget,
      );
      expect(find.text('No runtime logs'), findsOneWidget);

      level.value = RuntimeLogLevel.info;
      final droppedEntry = backend.pushRuntimeLog(
        level: RuntimeLogLevel.debug,
        target: 'CORE',
        message: 'evicted line',
      );
      backend.pushRuntimeLog(
        level: RuntimeLogLevel.info,
        target: 'CORE',
        message: 'mesh ready',
      );
      backend.pushRuntimeLog(
        level: RuntimeLogLevel.error,
        target: 'CORE::peer',
        message: 'peer timeout',
      );
      backend.dropRuntimeLogsBefore(droppedEntry.seq + 1);
      await controller.refresh();
      await tester.pump();

      expect(
        find.text('Runtime logging is off. Enable it to start recording.'),
        findsNothing,
      );
      expect(
        find.text(
          'Some older log lines were dropped before they could be read.',
        ),
        findsOneWidget,
      );
      expect(find.text('mesh ready'), findsOneWidget);
      expect(find.text('peer timeout'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'All 2'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'Error 1'), findsOneWidget);

      final infoRowBefore = tester.widget<RuntimeLogRow>(
        find.ancestor(
          of: find.text('mesh ready'),
          matching: find.byType(RuntimeLogRow),
        ),
      );
      await tester.tap(find.text('peer timeout'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Copy log line'), findsOneWidget);
      final infoRowAfter = tester.widget<RuntimeLogRow>(
        find.ancestor(
          of: find.text('mesh ready'),
          matching: find.byType(RuntimeLogRow),
        ),
      );
      expect(
        infoRowAfter,
        same(infoRowBefore),
        reason: 'expanding one log row does not rebuild sibling rows',
      );

      await tester.tap(find.byTooltip('Copy log line'));
      await tester.pump();
      expect(copied, contains('peer timeout'));

      await tester.tap(find.widgetWithText(FilterChip, 'Error 1'));
      await tester.pump();
      expect(find.text('mesh ready'), findsNothing);
      expect(find.text('peer timeout'), findsWidgets);

      await tester.tap(find.byTooltip('Export log file'));
      await tester.pump();
      expect(exported, contains('peer timeout'));

      await tester.tap(find.byTooltip('More log actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy logs'));
      await tester.pumpAndSettle();
      expect(copied, contains('peer timeout'));
      expect(copied, isNot(contains('mesh ready')));

      await tester.tap(find.byTooltip('Log settings'));
      await tester.pumpAndSettle();
      expect(find.byType(M3EBottomSheet), findsOneWidget);
      expect(
        tester.getSize(find.byType(M3EBottomSheet)).height,
        lessThan(
          tester.view.physicalSize.height / tester.view.devicePixelRatio * 0.75,
        ),
        reason: 'settings sheet shrink-wraps its content instead of filling desktop height',
      );
      expect(find.text('Max log count'), findsOneWidget);
      expect(find.text('Maximum lines kept in this viewer'), findsOneWidget);
      expect(find.textContaining('2,000 unread'), findsNothing);
      expect(find.text('Refresh interval'), findsOneWidget);
      await tester.tap(find.text('Max log count'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('500').last);
      await tester.pumpAndSettle();
      expect(settings.behavior.maxRuntimeLogs.value, 500);

      // Dismiss sheet, then search for something missing: Export disables while Clear stays enabled.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(SearchBar), 'does-not-exist');
      await tester.pump();
      expect(find.text('No matching logs'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.download_rounded),
            )
            .onPressed,
        isNull,
        reason: 'export disables when filtered list is empty',
      );
    },
  );
}
