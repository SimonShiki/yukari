import 'dart:async';
import 'dart:io';

import '../models/app_proxy.dart';
import 'system_command.dart';

part 'app_proxy_android_rules.dart';

/// Android UIDs per user profile (`UserHandle.PER_USER_RANGE`).
const _perUserUidRange = 100000;

/// Alternating priorities for hitless `ip rule` swaps, above Android `netd`
/// (`10000`) and below `local` (`0`).
const _prefA = 9500;
const _prefB = 9501;

/// Applies or reverts per-app policy routing for the Android root service.
abstract interface class AppProxyRouting {
  Future<void> apply(AppProxyConfig config);
  Future<void> revert();
}

/// No-op routing used on platforms other than the Android root service.
final class NoopAppProxyRouting implements AppProxyRouting {
  const NoopAppProxyRouting();

  @override
  Future<void> apply(AppProxyConfig config) async {}

  @override
  Future<void> revert() async {}
}

/// Manages Android `ip -4/-6 rule` policy routing to `lookup main` by UID.
final class AndroidAppProxyRouting implements AppProxyRouting {
  AndroidAppProxyRouting({
    SystemCommand? command,
    Future<String> Function()? readPackagesList,
    Future<List<int>> Function()? listUserIds,
    Future<bool> Function(int userId, String packageName)? userHasPackage,
  }) : _command = command ?? const ProcessSystemCommand(),
       _readPackagesList = readPackagesList ?? _defaultReadPackagesList,
       _listUserIds = listUserIds ?? _defaultListUserIds,
       _userHasPackage = userHasPackage ?? _defaultUserHasPackage;

  final SystemCommand _command;
  final Future<String> Function() _readPackagesList;
  final Future<List<int>> Function() _listUserIds;
  final Future<bool> Function(int userId, String packageName) _userHasPackage;

  Future<void> _queue = Future.value();

  static final _rulePref = RegExp(r'^(\d+):\s+(.*)$');

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final next = _queue.then((_) => action(), onError: (_) => action());
    _queue = next.then<void>((_) {}, onError: (_) {});
    return next;
  }

  @override
  Future<void> apply(AppProxyConfig config) => _enqueue(() async {
    final ranges = routingUidRanges(
      config,
      config.mode == AppProxyMode.all
          ? const {}
          : await _resolveUids(config.activePackages),
    );
    await _applyFamily('-4', ranges, requiredSuccess: true);
    await _applyFamily('-6', ranges, requiredSuccess: false);
  });

  @override
  Future<void> revert() => _enqueue(() async {
    await _revertFamily('-4');
    await _revertFamily('-6');
  });

  Future<Set<int>> _resolveUids(List<String> packages) async {
    if (packages.isEmpty) return const {};
    final appIds = parsePackagesList(await _readPackagesList());
    final extraUsers = [
      for (final user in await _listUserIds())
        if (user > 0) user,
    ];
    final uids = <int>{};
    for (final pkg in packages) {
      final appId = appIds[pkg];
      if (appId == null) continue;
      uids.add(appId);
      for (final userId in extraUsers) {
        if (await _userHasPackage(userId, pkg)) {
          uids.add(userId * _perUserUidRange + appId);
        }
      }
    }
    return uids;
  }

  Future<void> _applyFamily(
    String family,
    List<UidRange>? ranges, {
    required bool requiredSuccess,
  }) async {
    final existing = await _try('ip', [family, 'rule', 'show']);
    if (existing == null || existing.exitCode != 0) {
      if (requiredSuccess) {
        throw StateError('Failed to inspect $family policy rules');
      }
      return;
    }
    var countA = 0;
    var countB = 0;
    final legacyPrefs = <int>[];
    for (final rawLine in existing.stdout.split('\n')) {
      final match = _rulePref.firstMatch(rawLine.trim());
      if (match == null) continue;
      final pref = int.tryParse(match.group(1)!);
      if (pref == null) continue;
      if (pref == _prefA) {
        countA++;
      } else if (pref == _prefB) {
        countB++;
      } else if (pref < 32000 &&
          match.group(2)!.trim() == 'from all lookup main') {
        legacyPrefs.add(pref);
      }
    }

    final nextPref = countA > 0 ? _prefB : _prefA;
    final oldPref = nextPref == _prefA ? _prefB : _prefA;
    final oldCount = nextPref == _prefA ? countB : countA;

    final ruleArgs = ranges == null
        ? [
            ['from', 'all', 'lookup', 'main'],
          ]
        : [
            for (final r in ranges)
              ['uidrange', '${r.start}-${r.end}', 'lookup', 'main'],
          ];

    for (final rule in ruleArgs) {
      final res = await _try('ip', [
        family,
        'rule',
        'add',
        'pref',
        '$nextPref',
        ...rule,
      ]);
      if (res == null || res.exitCode != 0) {
        for (var i = 0; i < ruleArgs.length; i++) {
          await _try('ip', [family, 'rule', 'del', 'pref', '$nextPref']);
        }
        if (requiredSuccess) {
          throw StateError('Failed to add $family policy rule at $nextPref');
        }
        return;
      }
    }

    for (var i = 0; i < oldCount; i++) {
      await _try('ip', [family, 'rule', 'del', 'pref', '$oldPref']);
    }
    for (final pref in legacyPrefs) {
      await _try('ip', [
        family,
        'rule',
        'del',
        'pref',
        '$pref',
        'from',
        'all',
        'lookup',
        'main',
      ]);
    }
  }

  Future<void> _revertFamily(String family) async {
    final existing = await _try('ip', [family, 'rule', 'show']);
    if (existing == null || existing.exitCode != 0) return;
    for (final rawLine in existing.stdout.split('\n')) {
      final match = _rulePref.firstMatch(rawLine.trim());
      if (match == null) continue;
      final pref = int.tryParse(match.group(1)!);
      if (pref == _prefA || pref == _prefB) {
        await _try('ip', [family, 'rule', 'del', 'pref', '$pref']);
      }
    }
  }

  Future<CommandResult?> _try(String executable, List<String> arguments) async {
    try {
      return await _command.run(executable, arguments);
    } on ProcessException {
      return null;
    }
  }

  static Future<String> _defaultReadPackagesList() async {
    final file = File('/data/system/packages.list');
    if (!await file.exists()) return '';
    return file.readAsString();
  }

  static Future<List<int>> _defaultListUserIds() async {
    final dir = Directory('/data/user');
    if (!await dir.exists()) return const [0];
    final users = <int>[];
    await for (final entity in dir.list(followLinks: false)) {
      final name = entity.uri.pathSegments.lastWhere(
        (s) => s.isNotEmpty,
        orElse: () => '',
      );
      final id = int.tryParse(name);
      if (id != null) users.add(id);
    }
    return users;
  }

  static Future<bool> _defaultUserHasPackage(int userId, String pkg) =>
      Directory('/data/user/$userId/$pkg').exists();
}
