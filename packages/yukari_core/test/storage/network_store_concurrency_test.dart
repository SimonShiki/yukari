import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yukari_core/models/network.dart';
import 'package:yukari_core/storage/network_store.dart';

void main() {
  late Directory dir;
  late NetworkStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('yukari_store_lock_test_');
    store = NetworkStore.inDirectory(dir.path);
  });

  tearDown(() async {
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  });

  test('in-process concurrent mutate calls preserve all updates', () async {
    await Future.wait([
      for (var i = 0; i < 10; i++)
        store.mutate((networks) {
          networks['net-$i'] = Network()..networkName = 'name-$i';
        }),
    ]);

    final loaded = await store.load();
    expect(loaded, hasLength(10));
    for (var i = 0; i < 10; i++) {
      expect(loaded['net-$i']?.networkName, 'name-$i');
    }
  });

  test('cross-process mutate calls preserve all updates', () async {
    final helper = File(p.join(dir.path, 'writer.dart'));
    await helper.writeAsString('''
import 'package:yukari_core/models/network.dart';
import 'package:yukari_core/storage/network_store.dart';

Future<void> main(List<String> args) async {
  final store = NetworkStore.inDirectory(args[0]);
  final prefix = args[1];
  for (var i = 0; i < 5; i++) {
    await store.mutate((networks) {
      networks['\$prefix-\$i'] = Network()..networkName = '\$prefix-\$i';
    });
  }
}
''');

    final pkgConfig = (await Isolate.packageConfig)!.toFilePath();
    final p1 = await Process.start('dart', [
      '--packages=$pkgConfig',
      helper.path,
      dir.path,
      'p1',
    ]);
    final p2 = await Process.start('dart', [
      '--packages=$pkgConfig',
      helper.path,
      dir.path,
      'p2',
    ]);

    final local = Future.wait([
      for (var i = 0; i < 5; i++)
        store.mutate((networks) {
          networks['local-$i'] = Network()..networkName = 'local-$i';
        }),
    ]);

    final codes = await Future.wait([p1.exitCode, p2.exitCode]);
    await local;

    expect(codes, [0, 0]);
    final loaded = await store.load();
    expect(loaded, hasLength(15));
  });

  test('read-only store refuses mutate', () async {
    final ro = NetworkStore(store.file, readOnly: true);
    expect(() => ro.mutate((_) {}), throwsStateError);
  });
}
