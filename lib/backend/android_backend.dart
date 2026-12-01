import 'dart:async';
import 'dart:isolate';

import 'package:yukari_core/backend/ffi_backend.dart';
import 'package:yukari_core/bindings/easytier_ffi_native.dart' as native;
import 'package:yukari_core/models/models.dart';

import 'android_vpn.dart';
import 'android_vpn_config.dart';

export 'android_vpn_config.dart';

part 'android_backend_operations.dart';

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
  final _tunMembers = <String, AndroidVpnMember>{};
  final _lastAssignedInfo = <String, String>{};
  AndroidVpnConfig? _activeVpnConfig;
  int? _activeFd;
  bool _needsVpnRebuild = false;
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

    final candidate = AndroidVpnMember(id: id, network: network);
    await _runVpnOp(() async {
      final conflict = findVpnRouteConflict(_tunMembers.values, candidate);
      if (conflict != null) {
        throw StateError(conflict);
      }

      await super.start(id, network);
      final previousIds = _tunMembers.keys.toList();
      final previousFd = _activeFd;
      final previousConfig = _activeVpnConfig;
      final nextMembers = {..._tunMembers, id: candidate};
      final nextConfig = buildAndroidVpnConfig(
        nextMembers.values,
        appProxy: _appProxy(),
      );
      int? establishedFd;

      try {
        for (final activeId in previousIds) {
          await _detachQuietly(activeId);
        }
        final fd = establishedFd = await _startVpn(nextConfig);
        for (final activeId in nextMembers.keys) {
          await setTunFd(activeId, fd);
        }
        _tunMembers[id] = candidate;
        _activeVpnConfig = nextConfig;
        _activeFd = fd;
        _needsVpnRebuild = false;
      } catch (_) {
        await super.stop([id]);
        if (previousIds.isEmpty) {
          await _stopVpnQuietly();
          _clearVpnState();
        } else if (establishedFd != null && previousConfig != null) {
          try {
            await _rebuildVpn(
              previousConfig,
              activeFd: establishedFd,
              activeConfig: nextConfig,
            );
          } catch (_) {
            if (_activeFd == null) {
              await _stopVpnQuietly();
              _activeVpnConfig = null;
            }
          }
        } else if (previousFd != null) {
          for (final activeId in previousIds) {
            await _attachQuietly(activeId, previousFd);
          }
        }
        rethrow;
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
      final retryPendingStop = _tunMembers.isEmpty && _activeVpnConfig != null;
      if (!removesMember && !retryPendingStop) return;

      for (final id in ids) {
        _tunMembers.remove(id);
        _lastAssignedInfo.remove(id);
      }
      if (_tunMembers.isEmpty) {
        await _vpn.stop();
        // Keep _activeVpnConfig non-null until stop() succeeds so a later
        // retry or dispose() still releases a live VPN service.
        _clearVpnState();
        return;
      }

      final nextConfig = buildAndroidVpnConfig(
        _tunMembers.values,
        appProxy: _appProxy(),
      );
      _needsVpnRebuild = true;
      await _rebuildVpn(nextConfig);
    });
  }

  @override
  Future<void> applyAppProxy(AppProxyConfig config) => _runVpnOp(() async {
    if (_tunMembers.isEmpty) return;
    final nextConfig = buildAndroidVpnConfig(
      _tunMembers.values,
      appProxy: config,
    );
    if (nextConfig != _activeVpnConfig) {
      await _rebuildVpn(nextConfig);
    }
  });

  @override
  Future<Map<String, String>> collectInfos() async {
    while (_revoking != null) {
      try {
        await _revoking;
      } catch (_) {}
    }
    final infos = await readNetworkInfos();
    if (_tunMembers.isNotEmpty) {
      unawaited(_runVpnOp(() => _reconcileAssignedAddresses(infos)));
    }
    return infos;
  }

  /// Collects raw instance info from FFI. Overridable for tests.
  Future<Map<String, String>> readNetworkInfos() => super.collectInfos();

  /// Stops TUN instances and clears VPN state after Android revokes the VPN.
  Future<void> handleVpnRevoked() {
    late final Future<void> op;
    op = _runVpnOp(() async {
      final ids = _tunMembers.keys.toList();
      _tunMembers.clear();
      _lastAssignedInfo.clear();
      _clearVpnState();
      if (ids.isEmpty) return;
      onRevoked?.call(ids);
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
      if (_activeVpnConfig != null || _tunMembers.isNotEmpty) {
        for (final id in _tunMembers.keys.toList()) {
          await _detachQuietly(id);
        }
        await _stopVpnQuietly();
        _tunMembers.clear();
        _lastAssignedInfo.clear();
        _clearVpnState();
      }
    });
    await super.dispose();
  }

  /// Hands the instance keyed by [id] the TUN file descriptor [fd].
  /// Overridable, so the backend can be driven without an EasyTier instance.
  Future<void> setTunFd(String id, int fd) async =>
      await Isolate.run(() => native.setTunFd(id, fd));
}
