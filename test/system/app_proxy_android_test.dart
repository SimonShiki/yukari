import 'package:flutter_test/flutter_test.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/system/app_proxy_android.dart';

import '../fake_system_command.dart';

void main() {
  test('mergeUidRanges sorts, deduplicates, and merges adjacent UIDs', () {
    expect(mergeUidRanges([10002, 0, 10000, 10001, 10005, 10001]), [
      (start: 0, end: 0),
      (start: 10000, end: 10002),
      (start: 10005, end: 10005),
    ]);
  });

  test('complementUidRanges excludes positive UIDs and keeps UID 0', () {
    expect(complementUidRanges([0, 10001, 10002, 10005], maxUid: 20000), [
      (start: 0, end: 10000),
      (start: 10003, end: 10004),
      (start: 10006, end: 20000),
    ]);
    expect(complementUidRanges(const [], maxUid: 20000), [
      (start: 0, end: 20000),
    ]);
  });

  test('parsePackagesList extracts package names and positive UIDs', () {
    final parsed = parsePackagesList('''
com.example.one 10123 0 /data/user/0/com.example.one default:targetSdkVersion=34 none 0 0 1 @null
com.example.bad notanumber 0 /data/user/0/com.example.bad
com.example.root 0 0 /data
com.example.two 10124 1 /data/user/0/com.example.two
''');
    expect(parsed, {'com.example.one': 10123, 'com.example.two': 10124});
  });

  test('AndroidAppProxyRouting swaps 9500/9501 hitlessly and resolves multi-user UIDs', () async {
    final v4Rules = <int, List<String>>{
      32766: ['from all lookup main'],
    };
    final v6Rules = <int, List<String>>{
      32766: ['from all lookup main'],
    };
    // Simulate legacy yukari.sh rule at pref 1000.
    v4Rules[1000] = ['from all lookup main'];

    final cmd = FakeSystemCommand(
      runHandler: (exe, args) {
        if (exe != 'ip') return null;
        final rules = args[0] == '-4' ? v4Rules : v6Rules;
        final verb = args[2];
        if (verb == 'show') {
          final lines = [
            for (final entry in rules.entries)
              for (final body in entry.value) '${entry.key}:\t$body',
          ];
          return ok(lines.join('\n'));
        }
        if (verb == 'add') {
          final pref = int.parse(args[4]);
          final body = args.sublist(5).join(' ');
          rules.putIfAbsent(pref, () => []).add(body);
          return ok('');
        }
        if (verb == 'del') {
          final pref = int.parse(args[4]);
          final list = rules[pref];
          if (list != null && list.isNotEmpty) {
            list.removeAt(0);
            if (list.isEmpty) rules.remove(pref);
          }
          return ok('');
        }
        return null;
      },
    );

    final routing = AndroidAppProxyRouting(
      command: cmd,
      readPackagesList: () async =>
          'com.allowed 10100 0 /data\ncom.denied 10200 0 /data\n',
      listUserIds: () async => [0, 10],
      userHasPackage: (userId, pkg) async =>
          userId == 10 && pkg == 'com.allowed',
    );

    // Allow mode: UID 0 + 10100 + 10*100000+10100 (1010100), cleans legacy 1000.
    await routing.apply(
      AppProxyConfig.normalized(
        mode: AppProxyMode.allow,
        allowPackages: ['com.allowed'],
      ),
    );
    expect(v4Rules.containsKey(1000), isFalse);
    expect(v4Rules[9500], [
      'uidrange 0-0 lookup main',
      'uidrange 10100-10100 lookup main',
      'uidrange 1010100-1010100 lookup main',
    ]);
    expect(v6Rules[9500], v4Rules[9500]);

    // Deny mode: switches to 9501 first, then deletes 9500.
    await routing.apply(
      AppProxyConfig.normalized(
        mode: AppProxyMode.deny,
        denyPackages: ['com.denied'],
      ),
    );
    expect(v4Rules.containsKey(9500), isFalse);
    expect(v4Rules[9501], [
      'uidrange 0-10199 lookup main',
      'uidrange 10201-2147483647 lookup main',
    ]);

    // All mode: switches back to 9500 with `from all lookup main`.
    await routing.apply(const AppProxyConfig(mode: AppProxyMode.all));
    expect(v4Rules.containsKey(9501), isFalse);
    expect(v4Rules[9500], ['from all lookup main']);

    // Revert removes all yukari-managed priorities.
    await routing.revert();
    expect(v4Rules.containsKey(9500), isFalse);
    expect(v4Rules.containsKey(9501), isFalse);
    expect(v6Rules.containsKey(9500), isFalse);
    expect(v6Rules.containsKey(9501), isFalse);
  });

  test(
    'AndroidAppProxyRouting allow with empty packages allows only UID 0',
    () async {
      final v4Rules = <int, List<String>>{};
      final cmd = FakeSystemCommand(
        runHandler: (exe, args) {
          if (exe != 'ip' || args[0] != '-4') return ok('');
          if (args[2] == 'show') return ok('');
          if (args[2] == 'add') {
            final pref = int.parse(args[4]);
            v4Rules.putIfAbsent(pref, () => []).add(args.sublist(5).join(' '));
            return ok('');
          }
          return ok('');
        },
      );
      final routing = AndroidAppProxyRouting(
        command: cmd,
        readPackagesList: () async => '',
        listUserIds: () async => [0],
        userHasPackage: (_, _) async => false,
      );
      await routing.apply(const AppProxyConfig(mode: AppProxyMode.allow));
      expect(v4Rules[9500], ['uidrange 0-0 lookup main']);
    },
  );

  test('AndroidAppProxyRouting fails closed and preserves existing rules when add fails', () async {
    final v4Rules = <int, List<String>>{
      9500: ['from all lookup main'],
    };
    var addCount = 0;
    final cmd = FakeSystemCommand(
      runHandler: (exe, args) {
        if (exe != 'ip' || args[0] != '-4') return ok('');
        final verb = args[2];
        if (verb == 'show') {
          return ok(
            [
              for (final entry in v4Rules.entries)
                for (final body in entry.value) '${entry.key}:\t$body',
            ].join('\n'),
          );
        }
        if (verb == 'add') {
          addCount++;
          if (addCount == 2) return failed();
          final pref = int.parse(args[4]);
          v4Rules.putIfAbsent(pref, () => []).add(args.sublist(5).join(' '));
          return ok('');
        }
        if (verb == 'del') {
          final pref = int.parse(args[4]);
          final list = v4Rules[pref];
          if (list != null && list.isNotEmpty) {
            list.removeAt(0);
            if (list.isEmpty) v4Rules.remove(pref);
          }
          return ok('');
        }
        return ok('');
      },
    );
    final routing = AndroidAppProxyRouting(
      command: cmd,
      readPackagesList: () async => 'com.allowed 10100 0 /data\n',
      listUserIds: () async => [0],
      userHasPackage: (_, _) async => false,
    );

    await expectLater(
      routing.apply(
        AppProxyConfig.normalized(
          mode: AppProxyMode.allow,
          allowPackages: ['com.allowed'],
        ),
      ),
      throwsStateError,
    );
    expect(v4Rules[9500], ['from all lookup main']);
    expect(v4Rules.containsKey(9501), isFalse);
  });
}
