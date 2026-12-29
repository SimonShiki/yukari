import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yukari_core/daemon/service_cli.dart';

void main() {
  group('normalizeServiceDataDir', () {
    test('normalizes relative segments and trailing separators', () {
      final temp = Directory.systemTemp.createTempSync('yukari_cli_test_');
      addTearDown(() => temp.deleteSync(recursive: true));

      final raw = p.join(temp.path, 'sub', '..', 'data') + p.separator;
      expect(normalizeServiceDataDir(raw), p.join(temp.path, 'data'));
    });

    test('rejects empty, control-character, root, and file paths', () {
      final temp = Directory.systemTemp.createTempSync('yukari_cli_test_');
      addTearDown(() => temp.deleteSync(recursive: true));
      final regularFile = File(p.join(temp.path, 'not_a_dir'))
        ..writeAsStringSync('x');

      final root = p.rootPrefix(p.absolute(temp.path));
      for (final bad in [
        '',
        '   ',
        '/tmp/a\nExecStartPre=/bin/id',
        '/tmp/a\r\nb',
        '/tmp/a\x00b',
        root,
        regularFile.path,
      ]) {
        expect(
          () => normalizeServiceDataDir(bad),
          throwsArgumentError,
          reason: 'path=${bad.codeUnits}',
        );
      }
    });
  });

  group('runServiceCli validation', () {
    final cases = <String, List<String>>{
      'install rejects LF in --data-dir': [
        'install',
        '--data-dir',
        '/tmp/x\nExecStartPre=/bin/sh',
      ],
      'install rejects CRLF in --data-dir': [
        'install',
        '--data-dir',
        '/tmp/x\r\nProtectSystem=no',
      ],
      'install rejects NUL in --data-dir': [
        'install',
        '--data-dir',
        '/tmp/x\x00y',
      ],
      'install rejects negative --owner-uid': [
        'install',
        '--data-dir',
        '/tmp/yukari_valid',
        '--owner-uid',
        '-1',
      ],
      'install rejects (uid_t)-1 --owner-uid': [
        'install',
        '--data-dir',
        '/tmp/yukari_valid',
        '--owner-uid',
        '4294967295',
      ],
      'install rejects signed + prefix --owner-uid': [
        'install',
        '--data-dir',
        '/tmp/yukari_valid',
        '--owner-uid',
        '+1000',
      ],
      'run rejects LF in --data-dir': ['run', '--data-dir', '/tmp/x\ny'],
      'run rejects negative --owner-uid': [
        'run',
        '--data-dir',
        '/tmp/yukari_valid',
        '--owner-uid',
        '-1',
      ],
    };

    for (final MapEntry(:key, :value) in cases.entries) {
      test(key, () async {
        expect(await runServiceCli(value), 64);
      });
    }
  });
}
