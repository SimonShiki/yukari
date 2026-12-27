import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yukari/controllers/home/home_controller.dart';
import 'package:yukari/l10n/l10n.dart';
import 'package:yukari/models/available_update.dart';
import 'package:yukari/pages/home/widgets/update_banner.dart';
import 'package:yukari/signals/settings.dart';
import 'package:yukari/signals/updates.dart';
import 'package:yukari/widgets/card_surface/card_surface.dart';

import '../fake_autostart.dart';
import '../fake_backend.dart';

final _strings = lookupAppLocalizations(const Locale('en'));

AvailableUpdate _sampleUpdate() => AvailableUpdate(
  version: '1.4.0',
  pageUrlEn: Uri.parse('https://yukari.simonshiki.top/changelog#1.4.0'),
  pageUrlZh: Uri.parse('https://yukari.simonshiki.top/zh/changelog#1.4.0'),
  changelogMarkdown: '# :sparkles: Highlights\n\n* **Fast** update [docs](https://yukari.simonshiki.top/guide)',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await initSettings(autostart: FakeAutostart());
    resetUpdateSignalsForTest();
  });

  Future<({HomeController controller, List<Uri> launched})> pumpBanner(
    WidgetTester tester, {
    void Function()? onSiblingBuild,
  }) async {
    final launched = <Uri>[];
    final controller = HomeController(
      backend: FakeBackend(),
      probeServiceVersion: () async => null,
      launchUrl: (uri) async {
        launched.add(uri);
        return true;
      },
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Column(
            children: [
              Builder(
                builder: (_) {
                  onSiblingBuild?.call();
                  return const Text('Sibling');
                },
              ),
              UpdateBanner(controller: controller),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    return (controller: controller, launched: launched);
  }

  testWidgets('reacts to availableUpdate without rebuilding sibling widgets', (
    tester,
  ) async {
    var siblingBuilds = 0;
    await pumpBanner(tester, onSiblingBuild: () => siblingBuilds++);

    expect(find.text(_strings.updateBannerTitle('1.4.0')), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    expect(siblingBuilds, 1);

    availableUpdate.value = _sampleUpdate();
    await tester.pump();

    expect(find.text(_strings.updateBannerTitle('1.4.0')), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(siblingBuilds, 1);
  });

  testWidgets('opens release notes dialog and launches official website', (
    tester,
  ) async {
    final env = await pumpBanner(tester);
    availableUpdate.value = _sampleUpdate();
    await tester.pump();

    await tester.tap(find.text(_strings.updateBannerTitle('1.4.0')));
    await tester.pumpAndSettle();

    expect(find.text(_strings.updateDialogTitle('1.4.0')), findsOneWidget);
    expect(find.text('✨ Highlights'), findsOneWidget);

    await tester.tap(find.text(_strings.updateDownloadOnWebsite));
    await tester.pumpAndSettle();

    expect(env.launched, [
      Uri.parse('https://yukari.simonshiki.top/changelog#1.4.0'),
    ]);
  });

  testWidgets('dismisses the banner for this session via Later', (
    tester,
  ) async {
    await pumpBanner(tester);
    availableUpdate.value = _sampleUpdate();
    await tester.pump();

    await tester.tap(find.text(_strings.updateBannerTitle('1.4.0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_strings.updateLater));
    await tester.pumpAndSettle();

    expect(find.text(_strings.updateBannerTitle('1.4.0')), findsNothing);
  });

  testWidgets(
    'uses tertiaryContainer and dismisses directly from the trailing button',
    (tester) async {
      await pumpBanner(tester);
      availableUpdate.value = _sampleUpdate();
      await tester.pump();

      final banner = tester.widget<CardSurface>(find.byType(CardSurface));
      final scheme = Theme.of(
        tester.element(find.text(_strings.updateBannerTitle('1.4.0'))),
      ).colorScheme;
      expect(banner.color, scheme.tertiaryContainer);
      expect(find.byIcon(Icons.system_update_rounded), findsOneWidget);

      await tester.tap(find.byTooltip(_strings.updateBannerDismiss));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text(_strings.updateBannerTitle('1.4.0')), findsNothing);
    },
  );
}
