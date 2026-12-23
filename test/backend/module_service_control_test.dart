import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yukari/backend/system/module_service_control.dart';

void main() {
  late Directory directory;
  late File zip;
  late File log;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('yukari_install_script');
    addTearDown(() => directory.delete(recursive: true));
    zip = File(p.join(directory.path, 'yukari-service-module.zip'));
    log = File(p.join(directory.path, 'events.log'));
    await zip.writeAsString('module');
  });

  Future<ProcessResult> runWithFakeMagisk({required int exitCode}) async {
    final binDir = Directory(p.join(directory.path, 'bin'));
    await binDir.create();
    final magisk = File(p.join(binDir.path, 'magisk'));
    await magisk.writeAsString(
      '#!/bin/sh\n'
      'echo "magisk \$*" >> "${log.path}"\n'
      'exit $exitCode\n',
    );
    await Process.run('chmod', ['+x', magisk.path]);
    final script =
        'module() { echo "module \$*" >> "${log.path}"; }\n'
        '${ModuleServiceControl.installScript(zip.path)}';
    final path = '${binDir.path}:${Platform.environment['PATH'] ?? ''}';
    return Process.run('sh', ['-c', script], environment: {'PATH': path});
  }

  test(
    'keeps the downloaded zip when installation fails',
    skip: Platform.isWindows ? 'Requires POSIX sh' : false,
    () async {
      final result = await runWithFakeMagisk(exitCode: 1);

      expect(result.exitCode, 1);
      expect(zip.existsSync(), isTrue);
      expect(await log.readAsString(), 'magisk --install-module ${zip.path}\n');
    },
  );

  test(
    'removes the zip and restarts the module when installation succeeds',
    skip: Platform.isWindows ? 'Requires POSIX sh' : false,
    () async {
      final result = await runWithFakeMagisk(exitCode: 0);

      expect(result.exitCode, 0);
      expect(zip.existsSync(), isFalse);
      expect(
        await log.readAsString(),
        'magisk --install-module ${zip.path}\n'
        'module stop\n'
        'module start\n',
      );
    },
  );
}
