import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:yukari_core/storage/network_store.dart';

/// Watches `networks.json` for external changes (e.g. from `yukari-cli`) and
/// reloads on app resume without interrupting active editor drafts.
final class NetworkSync with WidgetsBindingObserver {
  NetworkSync({required this.store, required this.onExternalChange});

  final NetworkStore store;
  final Future<void> Function() onExternalChange;

  StreamSubscription<FileSystemEvent>? _watchSub;
  Timer? _debounce;
  bool _disposed = false;
  (DateTime modified, int size)? _lastSignature;

  /// Begins watching the store directory and app lifecycle.
  void start() {
    if (_disposed) return;
    recordKnownFileState();
    WidgetsBinding.instance.addObserver(this);
    final dir = store.file.parent;
    final targetName = p.basename(store.file.path);
    try {
      if (dir.existsSync()) {
        _watchSub = dir
            .watch(
              events:
                  FileSystemEvent.modify |
                  FileSystemEvent.create |
                  FileSystemEvent.move,
            )
            .listen((event) {
              if (p.basename(event.path) == targetName) {
                _scheduleReload();
              }
            }, onError: (_) {});
      }
    } catch (_) {
      // Directory watching may be unsupported in some sandboxed environments;
      // lifecycle resume checks still keep state fresh.
    }
  }

  /// Records the current file stat so self-writes do not trigger a reload.
  void recordKnownFileState() {
    _lastSignature = _readSignature();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_disposed) {
      unawaited(_reloadIfChanged());
    }
  }

  void _scheduleReload() {
    if (_disposed) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () {
      unawaited(_reloadIfChanged());
    });
  }

  Future<void> _reloadIfChanged() async {
    if (_disposed) return;
    final current = _readSignature();
    if (current == _lastSignature) return;
    _lastSignature = current;
    await onExternalChange();
  }

  (DateTime, int)? _readSignature() {
    try {
      final stat = store.file.statSync();
      if (stat.type == FileSystemEntityType.notFound) return null;
      return (stat.modified, stat.size);
    } catch (_) {
      return null;
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _debounce?.cancel();
    _watchSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}
