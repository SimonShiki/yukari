import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart' show protected, visibleForTesting;

import 'package:yukari_core/backend/ffi_backend.dart';
import 'package:yukari_core/bindings/easytier_ffi_native.dart' as native;
import 'package:yukari_core/models/models.dart';

import '../signals/locale.dart';
import 'android_vpn.dart';
import 'android_vpn_config.dart';

export 'android_vpn_config.dart';

part 'android_backend_operations.dart';

typedef _VpnState = ({
  AndroidVpnConfig config,
  int fd,
  List<String> attachedIds,
});

/// Runs instances in process and shares Android's VpnService across all
/// TUN-enabled networks via EasyTier's shared virtual NIC.
class AndroidBackend extends FfiBackend {
  AndroidBackend({
    AndroidVpn? vpn,
    this.onRevoked,
    AppProxyConfig Function()? appProxy,
  }) : _vpn = vpn ?? systemAndroidVpn,
       _ownsSystemRevoke = vpn == null,
       _appProxy = appProxy ?? _defaultAppProxy {
    if (_ownsSystemRevoke) {
      AndroidVpnService.setRevokeHandler(handleVpnRevoked);
    }
  }

  static AppProxyConfig _defaultAppProxy() => const AppProxyConfig();

  /// The Android VPN the app drives: the method channel, or a test's recorder.
  final AndroidVpn _vpn;
  final void Function(List<String> ids)? onRevoked;
  final bool _ownsSystemRevoke;
  final AppProxyConfig Function() _appProxy;

  /// Active TUN-enabled members keyed by network id.
  final _tunMembers = <String, Network>{};
  _VpnState? _vpnState;
  bool _dirty = false;
  Future<void> _vpnQueue = Future.value();
  Future<void>? _revoking;
  bool _disposing = false;

  @override
  Future<void> start(String id, Network network) async {
    if (_disposing) throw StateError('Backend disposed');
    if (network.flags.noTun) {
      await _runVpnOp(() => super.start(id, network));
      return;
    }

    await _runVpnOp(() async {
      await super.start(id, network);
      _tunMembers[id] = network;
      try {
        await _reconcile(requiredId: id);
      } catch (_) {
        _tunMembers.remove(id);
        await super.stop([id]);
        rethrow;
      }
    });
  }

  @override
  Future<void> patchConfig(String id, Network previous, Network next) async {
    if (_disposing) throw StateError('Backend disposed');
    await _runVpnOp(() async {
      await super.patchConfig(id, previous, next);
      if (_tunMembers.containsKey(id)) {
        _tunMembers[id] = next.copy();
        await _reconcile(requiredId: id);
      }
    });
  }

  /// Stops [ids] and updates or tears down the shared VPN service when any
  /// of them participated in it.
  @override
  Future<void> stop(List<String> ids) async {
    await _runVpnOp(() async {
      await super.stop(ids);
      final removesMember = ids.any(_tunMembers.containsKey);
      final retryPendingStop = _tunMembers.isEmpty && _vpnState != null;
      if (!removesMember && !retryPendingStop) return;

      final stopped = ids.toSet();
      _tunMembers.removeWhere((id, _) => stopped.contains(id));
      if (_vpnState case final active?) {
        _vpnState = (
          config: active.config,
          fd: active.fd,
          attachedIds: [
            for (final id in active.attachedIds)
              if (!stopped.contains(id)) id,
          ],
        );
      }
      await _reconcile();
    });
  }

  @override
  Future<void> applyAppProxy(AppProxyConfig config) => _runVpnOp(() async {
    if (_tunMembers.isEmpty) return;
    await _reconcile(appProxy: config);
  });

  @override
  Future<Map<String, Map<String, Object?>>> collectInfos() async {
    while (_revoking != null) {
      try {
        await _revoking;
      } catch (_) {}
    }
    final infos = await readNetworkInfos();
    if (_tunMembers.isNotEmpty) {
      unawaited(_runVpnOp(_reconcileQuietly));
    }
    return infos;
  }

  /// Collects raw instance info from FFI. Overridable for tests.
  @protected
  @visibleForTesting
  Future<Map<String, Map<String, Object?>>> readNetworkInfos() =>
      super.collectInfos();

  @override
  Future<Map<String, Object?>?> collectInstanceInfo(String id) async {
    while (_revoking != null) {
      try {
        await _revoking;
      } catch (_) {}
    }
    final info = await readInstanceInfo(id);
    if (_tunMembers.isNotEmpty) {
      unawaited(_runVpnOp(_reconcileQuietly));
    }
    return info;
  }

  /// Collects raw single-instance info from FFI. Overridable for tests.
  @protected
  @visibleForTesting
  Future<Map<String, Object?>?> readInstanceInfo(String id) =>
      super.collectInstanceInfo(id);

  /// Stops TUN instances and clears VPN state after Android revokes the VPN.
  @visibleForTesting
  Future<void> handleVpnRevoked() {
    late final Future<void> op;
    op =
        _runVpnOp(() async {
          final ids = _tunMembers.keys.toList();
          _tunMembers.clear();
          _clearVpnState();
          if (ids.isEmpty) return;
          onRevoked?.call(ids);
          await _detachAllQuietly();
          await super.stop(ids);
        }).whenComplete(() {
          if (identical(_revoking, op)) _revoking = null;
        });
    _revoking = op;
    return op;
  }

  @override
  Future<TunAccess> tunAccess(Network network) async =>
      network.flags.noTun || await _vpn.requestPermission()
      ? TunAccess.granted
      : TunAccess.denied;

  /// Releases the backend, tearing down any shared VPN service it still owns.
  @override
  Future<void> dispose() async {
    _disposing = true;
    if (_ownsSystemRevoke) {
      AndroidVpnService.setRevokeHandler(null);
    }
    await _runVpnOp(() async {
      if (_vpnState != null || _tunMembers.isNotEmpty) {
        await _detachAllQuietly();
        await _stopVpnQuietly();
        _tunMembers.clear();
        _clearVpnState();
      }
    });
    await super.dispose();
  }

  /// Queries EasyTier's live mobile TUN configuration for [ids].
  /// Overridable for tests.
  @protected
  @visibleForTesting
  Future<MobileTunConfig> getMobileTunConfig(List<String> ids) =>
      Isolate.run(() => native.getMobileTunConfig(ids));

  /// Attaches [fd] (or detaches when [fd] <= 0) for [ids].
  /// Overridable for tests.
  @protected
  @visibleForTesting
  Future<MobileTunConfig> attachMobileTunFd(
    int fd, [
    List<String> ids = const [],
  ]) => Isolate.run(() => native.attachMobileTunFd(fd, ids));
}
