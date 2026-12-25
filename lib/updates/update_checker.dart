import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Locale;

import 'package:package_info_plus/package_info_plus.dart';

import '../models/available_update.dart';

/// Host that serves Yukari update manifests, changelogs, and download pages.
const officialWebsiteHost = 'yukari.simonshiki.top';

/// Static CDN endpoint holding only the latest stable release metadata.
final latestUpdatesEndpoint = Uri.https(
  officialWebsiteHost,
  '/updates/latest.json',
);

const _latestMaxBytes = 64 * 1024;
const _changelogMaxBytes = 256 * 1024;
const _requestTimeout = Duration(seconds: 8);
const _schemaVersion = 1;

final _semverRe = RegExp(
  r'^v?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$',
);

/// Parsed semantic version (core numbers + optional prerelease tag).
final class ParsedVersion {
  const ParsedVersion(this.major, this.minor, this.patch, this.prerelease);

  final int major;
  final int minor;
  final int patch;
  final String? prerelease;

  bool get isPrerelease => prerelease != null;

  static ParsedVersion? tryParse(String raw) {
    final match = _semverRe.firstMatch(raw.trim());
    if (match == null) return null;
    final major = int.tryParse(match.group(1)!);
    final minor = int.tryParse(match.group(2)!);
    final patch = int.tryParse(match.group(3)!);
    if (major == null || minor == null || patch == null) return null;
    return ParsedVersion(major, minor, patch, match.group(4));
  }

  int compareCoreTo(ParsedVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }
}

/// Returns true only when [remote] is a valid non-prerelease version strictly
/// newer than [current].
bool isNewerStableVersion({required String current, required String remote}) {
  final currentParsed = ParsedVersion.tryParse(current);
  final remoteParsed = ParsedVersion.tryParse(remote);
  if (currentParsed == null || remoteParsed == null) return false;
  if (remoteParsed.isPrerelease) return false;
  return remoteParsed.compareCoreTo(currentParsed) > 0;
}

/// Validates that [uri] points strictly to HTTPS on [officialWebsiteHost].
bool isAllowedUpdateUri(Uri uri) =>
    uri.scheme == 'https' &&
    uri.host.toLowerCase() == officialWebsiteHost &&
    uri.userInfo.isEmpty &&
    (!uri.hasPort || uri.port == 443);

/// Opens [url] through [launch] only when [isAllowedUpdateUri] passes.
Future<bool> launchAllowedUpdateUri(
  Uri url,
  Future<bool> Function(Uri url) launch,
) async {
  if (!isAllowedUpdateUri(url)) return false;
  return launch(url);
}

/// Outcome of checking the official website for a newer stable release.
sealed class UpdateCheckResult {
  const UpdateCheckResult();
}

final class UpdateCheckUpToDate extends UpdateCheckResult {
  const UpdateCheckUpToDate();
}

final class UpdateCheckAvailable extends UpdateCheckResult {
  const UpdateCheckAvailable(this.update);

  final AvailableUpdate update;
}

final class UpdateCheckFailed extends UpdateCheckResult {
  const UpdateCheckFailed(this.error);

  final Object error;
}

typedef _ManifestEntry = ({
  AvailableUpdate update,
  Uri changelogUrlEn,
  Uri changelogUrlZh,
});

/// Fetches `/updates/latest.json` (and localized changelog JSON on demand) from
/// the Yukari website. Never downloads or installs binaries.
class UpdateChecker {
  UpdateChecker({
    Future<String?> Function()? appVersion,
    Future<String> Function(Uri uri, {required int maxBytes})? fetchText,
    Uri? endpoint,
  }) : _appVersion = appVersion ?? _installedVersion,
       _fetchText = fetchText ?? _httpGetText,
       _endpoint = endpoint ?? latestUpdatesEndpoint;

  final Future<String?> Function() _appVersion;
  final Future<String> Function(Uri uri, {required int maxBytes}) _fetchText;
  final Uri _endpoint;

  Future<UpdateCheckResult> check({required Locale locale}) async {
    try {
      final current = (await _appVersion())?.trim();
      if (current == null || current.isEmpty) {
        return const UpdateCheckUpToDate();
      }
      final rawLatest = await _fetchText(_endpoint, maxBytes: _latestMaxBytes);
      final parsed = _parseLatestManifest(jsonDecode(rawLatest));
      if (parsed == null) return const UpdateCheckUpToDate();
      if (!isNewerStableVersion(
        current: current,
        remote: parsed.update.version,
      )) {
        return const UpdateCheckUpToDate();
      }
      return UpdateCheckAvailable(await _attachChangelog(parsed, locale));
    } catch (error) {
      return UpdateCheckFailed(error);
    }
  }

  Future<AvailableUpdate> _attachChangelog(
    _ManifestEntry entry,
    Locale locale,
  ) async {
    try {
      final changelogUrl = locale.languageCode == 'zh'
          ? entry.changelogUrlZh
          : entry.changelogUrlEn;
      final raw = await _fetchText(changelogUrl, maxBytes: _changelogMaxBytes);
      final map = jsonDecode(raw);
      if (map is! Map<String, Object?>) return entry.update;
      if (map['schemaVersion'] != _schemaVersion) return entry.update;
      final markdown = map['markdown'];
      final trimmed = markdown is String ? markdown.trim() : null;
      return entry.update.withChangelog(
        markdown: trimmed == null || trimmed.isEmpty ? null : trimmed,
        isFallback: map['isFallback'] == true,
      );
    } catch (_) {
      return entry.update;
    }
  }
}

_ManifestEntry? _parseLatestManifest(Object? raw) {
  if (raw is! Map<String, Object?>) return null;
  if (raw['schemaVersion'] != _schemaVersion) return null;
  final stable = raw['stable'];
  if (stable == null) return null;
  if (stable is! Map<String, Object?>) {
    throw const FormatException('Invalid stable entry in latest.json');
  }
  final version = _nonEmptyString(stable['version']);
  final pageEn = _allowedUri(stable['pageUrl'], 'en');
  final pageZh = _allowedUri(stable['pageUrl'], 'zh');
  final logEn = _allowedUri(stable['changelogUrl'], 'en');
  final logZh = _allowedUri(stable['changelogUrl'], 'zh');
  if (version == null ||
      pageEn == null ||
      pageZh == null ||
      logEn == null ||
      logZh == null) {
    throw const FormatException('Incomplete stable metadata in latest.json');
  }
  return (
    update: AvailableUpdate(
      version: version,
      pageUrlEn: pageEn,
      pageUrlZh: pageZh,
    ),
    changelogUrlEn: logEn,
    changelogUrlZh: logZh,
  );
}

String? _nonEmptyString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

Uri? _allowedUri(Object? container, String locale) {
  if (container is! Map<String, Object?>) return null;
  final raw = _nonEmptyString(container[locale]);
  if (raw == null) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null || !isAllowedUpdateUri(uri)) return null;
  return uri;
}

Future<String?> _installedVersion() async =>
    (await PackageInfo.fromPlatform()).version;

Future<String> _httpGetText(Uri uri, {required int maxBytes}) async {
  final client = HttpClient()..connectionTimeout = _requestTimeout;
  try {
    final request = await client.getUrl(uri).timeout(_requestTimeout);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(_requestTimeout);
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException(
        'Unexpected HTTP ${response.statusCode}',
        uri: uri,
      );
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(_requestTimeout)) {
      bytes.add(chunk);
      if (bytes.length > maxBytes) {
        throw HttpException('Update response exceeded size limit', uri: uri);
      }
    }
    return utf8.decode(bytes.takeBytes());
  } finally {
    client.close(force: true);
  }
}
