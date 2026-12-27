import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yukari/signals/settings.dart';
import 'package:yukari/signals/updates.dart';
import 'package:yukari/updates/update_checker.dart';

import '../fake_autostart.dart';

String _latestJson(String version) => jsonEncode({
  'schemaVersion': 1,
  'generatedAt': '2026-12-25T10:00:00Z',
  'stable': {
    'version': version,
    'pageUrl': {
      'en': 'https://yukari.simonshiki.top/changelog#$version',
      'zh': 'https://yukari.simonshiki.top/zh/changelog#$version',
    },
    'changelogUrl': {
      'en': 'https://yukari.simonshiki.top/updates/changelogs/$version.en.json',
      'zh': 'https://yukari.simonshiki.top/updates/changelogs/$version.zh.json',
    },
  },
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await initSettings(autostart: FakeAutostart());
    resetUpdateSignalsForTest();
  });

  test('does not check automatically when disabled (default)', () async {
    var calls = 0;
    final checker = UpdateChecker(
      appVersion: () async => '1.3.0',
      fetchText: (_, {required maxBytes}) async {
        calls++;
        return _latestJson('1.4.0');
      },
    );

    await startAutoUpdateCheck(checker: checker, isStableBuild: true);
    expect(calls, 0);
    expect(availableUpdate.value, isNull);
  });

  test('does not check automatically on non-stable builds', () async {
    settings.behavior.setAutoCheckUpdates(true);
    var calls = 0;
    final checker = UpdateChecker(
      appVersion: () async => '1.3.0',
      fetchText: (_, {required maxBytes}) async {
        calls++;
        return _latestJson('1.4.0');
      },
    );

    await startAutoUpdateCheck(checker: checker, isStableBuild: false);
    expect(calls, 0);
    expect(availableUpdate.value, isNull);
  });

  test('checks once per session when enabled on a stable build', () async {
    settings.behavior.setAutoCheckUpdates(true);
    var calls = 0;
    final checker = UpdateChecker(
      appVersion: () async => '1.3.0',
      fetchText: (uri, {required maxBytes}) async {
        if (uri.path.endsWith('/latest.json')) {
          calls++;
          return _latestJson('1.4.0');
        }
        return jsonEncode({'schemaVersion': 1, 'markdown': 'Notes'});
      },
    );

    await startAutoUpdateCheck(checker: checker, isStableBuild: true);
    await startAutoUpdateCheck(checker: checker, isStableBuild: true);
    expect(calls, 1);
    expect(pendingUpdateBanner.value?.version, '1.4.0');
  });

  test('swallows errors silently during auto check', () async {
    settings.behavior.setAutoCheckUpdates(true);
    final checker = UpdateChecker(
      appVersion: () async => '1.3.0',
      fetchText: (_, {required maxBytes}) async => throw StateError('offline'),
    );

    await expectLater(
      startAutoUpdateCheck(checker: checker, isStableBuild: true),
      completes,
    );
    expect(availableUpdate.value, isNull);
  });

  test(
    'dismiss hides the banner for this session and manual check restores it',
    () async {
      final checker = UpdateChecker(
        appVersion: () async => '1.3.0',
        fetchText: (uri, {required maxBytes}) async {
          if (uri.path.endsWith('/latest.json')) return _latestJson('1.4.0');
          return jsonEncode({'schemaVersion': 1, 'markdown': 'Notes'});
        },
      );

      await checkForUpdatesNow(checker: checker);
      expect(pendingUpdateBanner.value?.version, '1.4.0');

      dismissUpdateForSession('1.4.0');
      expect(pendingUpdateBanner.value, isNull);

      await checkForUpdatesNow(checker: checker);
      expect(pendingUpdateBanner.value?.version, '1.4.0');
    },
  );
}
