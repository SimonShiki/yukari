import 'package:test/test.dart';
import 'package:yukari_core/storage/app_data_dir.dart';

void main() {
  test(
    'Linux uses XDG_DATA_HOME when set and falls back to ~/.local/share',
    () {
      expect(
        resolveDefaultDataDir(
          operatingSystem: 'linux',
          environment: {'HOME': '/home/alice', 'XDG_DATA_HOME': '/data/xdg'},
          directoryExists: (_) => false,
        ),
        '/data/xdg/top.simonshiki.yukari',
      );
      expect(
        resolveDefaultDataDir(
          operatingSystem: 'linux',
          environment: {'HOME': '/home/alice'},
          directoryExists: (_) => false,
        ),
        '/home/alice/.local/share/top.simonshiki.yukari',
      );
    },
  );

  test(
    'Linux falls back to legacy yukari directory only if primary is absent',
    () {
      expect(
        resolveDefaultDataDir(
          operatingSystem: 'linux',
          environment: {'HOME': '/home/alice'},
          directoryExists: (p) => p == '/home/alice/.local/share/yukari',
        ),
        '/home/alice/.local/share/yukari',
      );
    },
  );

  test('Windows uses APPDATA with top.simonshiki/yukari', () {
    expect(
      resolveDefaultDataDir(
        operatingSystem: 'windows',
        environment: {'APPDATA': r'C:\Users\Alice\AppData\Roaming'},
      ),
      r'C:\Users\Alice\AppData\Roaming\top.simonshiki\yukari',
    );
  });

  test('macOS uses Application Support/top.simonshiki.yukari', () {
    expect(
      resolveDefaultDataDir(
        operatingSystem: 'macos',
        environment: {'HOME': '/Users/alice'},
      ),
      '/Users/alice/Library/Application Support/top.simonshiki.yukari',
    );
  });

  test('fails closed when required environment variables are missing', () {
    expect(
      () => resolveDefaultDataDir(
        operatingSystem: 'linux',
        environment: const {},
      ),
      throwsStateError,
    );
    expect(
      () => resolveDefaultDataDir(
        operatingSystem: 'windows',
        environment: const {},
      ),
      throwsStateError,
    );
    expect(
      () => resolveDefaultDataDir(
        operatingSystem: 'macos',
        environment: const {},
      ),
      throwsStateError,
    );
  });
}
