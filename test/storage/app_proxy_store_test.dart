import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/storage/app_proxy_store.dart';

void main() {
  test(
    'AppProxyConfig normalizes, keeps separate lists, and round-trips JSON',
    () {
      final config = AppProxyConfig.normalized(
        mode: AppProxyMode.allow,
        allowPackages: [' com.b ', 'com.a', '', 'com.a'],
        denyPackages: ['org.z', 'org.a'],
      );
      expect(config.allowPackages, ['com.a', 'com.b']);
      expect(config.denyPackages, ['org.a', 'org.z']);
      expect(config.activePackages, ['com.a', 'com.b']);

      final switchedToDeny = config.copyWith(mode: AppProxyMode.deny);
      expect(switchedToDeny.allowPackages, ['com.a', 'com.b']);
      expect(switchedToDeny.activePackages, ['org.a', 'org.z']);

      final toggled = switchedToDeny
          .togglePackage('org.m')
          .togglePackage('org.a');
      expect(toggled.denyPackages, ['org.m', 'org.z']);
      expect(toggled.allowPackages, ['com.a', 'com.b']);

      final roundTripped = AppProxyConfig.fromJson(toggled.toJson());
      expect(roundTripped, toggled);
    },
  );

  test('AppProxyStore loads defaults, saves, and enforces readOnly', () async {
    final dir = Directory.systemTemp.createTempSync('yukari_app_proxy_test_');
    addTearDown(() => dir.deleteSync(recursive: true));

    final store = AppProxyStore.inDirectory(dir.path);
    expect(await store.load(), const AppProxyConfig());

    final saved = AppProxyConfig.normalized(
      mode: AppProxyMode.deny,
      allowPackages: ['com.allow'],
      denyPackages: ['com.deny'],
    );
    await store.save(saved);
    expect(await store.load(), saved);

    final ro = AppProxyStore.inDirectory(dir.path, readOnly: true);
    expect(await ro.load(), saved);
    await expectLater(ro.save(const AppProxyConfig()), throwsStateError);
    expect(File(p.join(dir.path, 'app_proxy.json')).existsSync(), isTrue);
  });
}
