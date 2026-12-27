import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:yukari/updates/update_checker.dart';

String _latestJson({
  int schemaVersion = 1,
  String version = '1.4.0',
  String pageHost = 'https://yukari.simonshiki.top',
  String changelogHost = 'https://yukari.simonshiki.top',
}) => jsonEncode({
  'schemaVersion': schemaVersion,
  'generatedAt': '2026-12-25T10:00:00Z',
  'stable': {
    'version': version,
    'pageUrl': {
      'en': '$pageHost/changelog#$version',
      'zh': '$pageHost/zh/changelog#$version',
    },
    'changelogUrl': {
      'en': '$changelogHost/updates/changelogs/$version.en.json',
      'zh': '$changelogHost/updates/changelogs/$version.zh.json',
    },
  },
});

void main() {
  group('version comparison', () {
    test('compares semver numerically and ignores build metadata', () {
      expect(isNewerStableVersion(current: '1.9.0', remote: '1.10.0'), isTrue);
      expect(
        isNewerStableVersion(current: '1.3.1+1', remote: '1.3.1'),
        isFalse,
      );
      expect(isNewerStableVersion(current: '1.3.1+1', remote: '1.3.2'), isTrue);
      expect(isNewerStableVersion(current: '1.4.0', remote: '1.3.9'), isFalse);
    });

    test('rejects prerelease or malformed remote versions', () {
      expect(
        isNewerStableVersion(current: '1.3.0', remote: '1.4.0-canary.1'),
        isFalse,
      );
      expect(
        isNewerStableVersion(current: '1.3.0', remote: 'canary-123-1'),
        isFalse,
      );
      expect(isNewerStableVersion(current: 'bad', remote: '1.4.0'), isFalse);
    });
  });

  group('URL allowlist', () {
    test('accepts only HTTPS URLs on the official website host', () {
      expect(
        isAllowedUpdateUri(
          Uri.parse('https://yukari.simonshiki.top/zh/changelog#1.4.0'),
        ),
        isTrue,
      );
      expect(
        isAllowedUpdateUri(
          Uri.parse('http://yukari.simonshiki.top/changelog#1.4.0'),
        ),
        isFalse,
      );
      expect(
        isAllowedUpdateUri(Uri.parse('https://evil.example/changelog#1.4.0')),
        isFalse,
      );
      expect(
        isAllowedUpdateUri(
          Uri.parse('https://user@yukari.simonshiki.top/changelog#1.4.0'),
        ),
        isFalse,
      );
      expect(
        isAllowedUpdateUri(
          Uri.parse('https://yukari.simonshiki.top:8443/changelog#1.4.0'),
        ),
        isFalse,
      );
    });

    test('refuses to launch disallowed URLs', () async {
      final launched = <Uri>[];
      final ok = await launchAllowedUpdateUri(
        Uri.parse('https://evil.example/phish'),
        (uri) async {
          launched.add(uri);
          return true;
        },
      );
      expect(ok, isFalse);
      expect(launched, isEmpty);
    });
  });

  group('UpdateChecker', () {
    test('returns available update with localized changelog', () async {
      final requested = <Uri>[];
      final checker = UpdateChecker(
        appVersion: () async => '1.3.0',
        fetchText: (uri, {required maxBytes}) async {
          requested.add(uri);
          if (uri.path.endsWith('/latest.json')) {
            return _latestJson();
          }
          return jsonEncode({
            'schemaVersion': 1,
            'isFallback': false,
            'markdown': '# 更新\n\n* 新功能',
          });
        },
      );

      final result = await checker.check(locale: const Locale('zh'));
      expect(result, isA<UpdateCheckAvailable>());
      final update = (result as UpdateCheckAvailable).update;
      expect(update.version, '1.4.0');
      expect(update.changelogMarkdown, '# 更新\n\n* 新功能');
      expect(update.changelogIsFallback, isFalse);
      expect(requested.last.path, '/updates/changelogs/1.4.0.zh.json');
    });

    test('still notifies when changelog fetch fails', () async {
      final checker = UpdateChecker(
        appVersion: () async => '1.3.0',
        fetchText: (uri, {required maxBytes}) async {
          if (uri.path.endsWith('/latest.json')) return _latestJson();
          throw StateError('timeout');
        },
      );

      final result = await checker.check(locale: const Locale('en'));
      expect(result, isA<UpdateCheckAvailable>());
      final update = (result as UpdateCheckAvailable).update;
      expect(update.version, '1.4.0');
      expect(update.changelogMarkdown, isNull);
    });

    test('fails closed when manifest contains an untrusted host', () async {
      final checker = UpdateChecker(
        appVersion: () async => '1.3.0',
        fetchText: (_, {required maxBytes}) async =>
            _latestJson(pageHost: 'https://evil.example'),
      );

      final result = await checker.check(locale: const Locale('en'));
      expect(result, isA<UpdateCheckFailed>());
    });

    test('returns up to date when remote is not newer', () async {
      final checker = UpdateChecker(
        appVersion: () async => '1.4.0',
        fetchText: (_, {required maxBytes}) async => _latestJson(),
      );

      final result = await checker.check(locale: const Locale('en'));
      expect(result, isA<UpdateCheckUpToDate>());
    });
  });
}
