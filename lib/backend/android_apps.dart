import 'dart:io';

import 'package:flutter/services.dart';

import '../models/installed_app.dart';

/// Source of installed Android applications and their launcher icons.
abstract interface class InstalledAppsSource {
  Future<List<InstalledApp>> listApps();
  Uint8List? cachedIcon(String packageName);
  Future<Uint8List?> loadIcon(String packageName);
}

/// MethodChannel-backed [InstalledAppsSource] for Android, caching icons in
/// memory and coalescing concurrent icon requests per package.
final class AndroidInstalledApps implements InstalledAppsSource {
  AndroidInstalledApps({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('top.simonshiki.yukari/apps');

  final MethodChannel _channel;
  final _icons = <String, Uint8List?>{};
  final _inFlight = <String, Future<Uint8List?>>{};

  @override
  Future<List<InstalledApp>> listApps() async {
    if (!Platform.isAndroid) return const [];
    final raw = await _channel.invokeMethod<List<Object?>>(
      'listInstalledApps',
    );
    if (raw == null) return const [];
    return [
      for (final item in raw)
        if (item is Map<Object?, Object?>) InstalledApp.fromMap(item),
    ];
  }

  @override
  Uint8List? cachedIcon(String packageName) => _icons[packageName];

  @override
  Future<Uint8List?> loadIcon(String packageName) {
    if (_icons.containsKey(packageName)) {
      return Future.value(_icons[packageName]);
    }
    return _inFlight.putIfAbsent(packageName, () => _fetchIcon(packageName));
  }

  Future<Uint8List?> _fetchIcon(String packageName) async {
    try {
      if (!Platform.isAndroid) return null;
      final bytes = await _channel.invokeMethod<Uint8List>('getAppIcon', {
        'packageName': packageName,
        'size': 96,
      });
      _icons[packageName] = bytes;
      return bytes;
    } catch (_) {
      return null;
    } finally {
      _inFlight.remove(packageName);
    }
  }
}
