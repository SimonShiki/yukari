import 'package:package_info_plus/package_info_plus.dart';
import 'package:signals/signals.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/available_update.dart';
import '../../signals/locale.dart';
import '../../signals/updates.dart' as updates;
import '../../updates/app_channel.dart';
import '../../updates/update_checker.dart';

/// The About page's state: the installed app version, and the repository link.
///
/// The version lookup and the URL launcher are injected so widget tests never
/// reach the platform plugins; the defaults are package_info_plus and
/// url_launcher. The page only builds widgets and calls these members (AGENTS.md
/// § Architecture).
class AboutController {
  AboutController({
    required this.showMessage,
    Future<String?> Function()? appVersion,
    Future<bool> Function(Uri url)? launch,
    this._updateChecker,
    String? channel,
  }) : _appVersion = appVersion ?? _installedVersion,
       _launch = launch ?? _launchExternally,
       _channel = channel ?? appChannel;

  /// Reports a user-visible outcome; the page shows it in a snackbar.
  final void Function(String message) showMessage;

  final Future<String?> Function() _appVersion;
  final Future<bool> Function(Uri url) _launch;
  final UpdateChecker? _updateChecker;
  final String _channel;

  /// Where Yukari's source code lives.
  static final Uri repository = Uri.parse(
    'https://github.com/SimonShiki/yukari',
  );

  /// Yukari's official website.
  static final Uri website = Uri.parse('https://yukari.simonshiki.top');

  /// The installed app version, or null while it is unknown or unavailable.
  final version = signal<String?>(null);

  /// Whether a manual update check is currently in flight.
  final checkingUpdates = signal<bool>(false);

  /// Build channel shown when checking updates from a canary/dev build.
  String get channel => _channel;

  /// Whether this build is an official stable release.
  bool get isStableBuild => isStableChannel(_channel);

  bool _disposed = false;

  /// Reads the app version once, called from the page's initState.
  ///
  /// A version the platform cannot report is no version at all: the page omits
  /// the line instead of showing a placeholder.
  Future<void> loadVersion() async {
    String? loaded;
    try {
      loaded = await _appVersion();
    } catch (_) {
      loaded = null;
    }
    if (_disposed) return;
    final trimmed = loaded?.trim();
    version.value = trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  /// Opens [repository], reporting a failure instead of throwing into the UI.
  Future<void> openSourceCode() => _openUrl(repository);

  /// Opens [website], reporting a failure instead of throwing into the UI.
  Future<void> openWebsite() => _openUrl(website);

  /// Opens [url] only when it points to HTTPS on the official website.
  Future<void> openUpdateUrl(Uri url) async {
    try {
      if (await launchAllowedUpdateUri(url, _launch)) return;
      _fail(url.toString());
    } catch (error) {
      _fail('$error');
    }
  }

  /// Manually checks the official website for a newer stable release.
  Future<AvailableUpdate?> checkForUpdates() async {
    if (_disposed || checkingUpdates.value) return null;
    checkingUpdates.value = true;
    try {
      final result = await updates.checkForUpdatesNow(
        checker: _updateChecker,
      );
      if (_disposed) return null;
      switch (result) {
        case UpdateCheckAvailable(:final update):
          return update;
        case UpdateCheckUpToDate():
          showMessage(
            isStableBuild
                ? l10n.value.updateUpToDate
                : l10n.value.updateNonStableHint(_channel),
          );
          return null;
        case UpdateCheckFailed(:final error):
          showMessage(l10n.value.updateCheckFailed('$error'));
          return null;
      }
    } finally {
      if (!_disposed) checkingUpdates.value = false;
    }
  }

  Future<void> _openUrl(Uri url) async {
    try {
      if (await _launch(url)) return;
      _fail(url.toString());
    } catch (error) {
      _fail('$error');
    }
  }

  void _fail(String error) {
    if (_disposed) return;
    showMessage(l10n.value.aboutOpenFailed(error));
  }

  /// Frees the signals this controller owns.
  void dispose() {
    _disposed = true;
    version.dispose();
    checkingUpdates.dispose();
  }
}

/// The real version lookup, [PackageInfo.fromPlatform].
Future<String?> _installedVersion() async =>
    (await PackageInfo.fromPlatform()).version;

/// The real launcher: hand web links to the platform's browser or app.
Future<bool> _launchExternally(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);
