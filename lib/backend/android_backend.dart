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
  final _tunMembers = <String, Network>{};
  var _attachedNames = <String>[];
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

    await _runVpnOp(() async {
      await super.start(id, network);
      final nextMembers = {..._tunMembers, id: network};
      final preferredIds = _orderedMemberIds(id);
      final previousIds = _attachedNames.isNotEmpty
          ? [..._attachedNames]
          : _tunMembers.keys.toList();
      final previousFd = _activeFd;
      final previousConfig = _activeVpnConfig;
      AndroidVpnConfig? nextConfig;
      int? establishedFd;
      var detachedPrevious = false;

      try {
        final tunConfig = await getMobileTunConfig(preferredIds);
        if (tunConfig.rejectedErrorFor(id) case final error?) {
          throw StateError(error);
        }
        if (tunConfig.addresses.isEmpty) {
          // DHCP-pending startup: EasyTier omits addresses until a lease
          // arrives; collectInfos() will reconcile and establish the VPN.
          _tunMembers[id] = network;
          return;
        }

        final candidateConfig = nextConfig = buildAndroidVpnConfig(
          tunConfig,
          nextMembers,
          appProxy: _appProxy(),
        );
        if (_activeVpnConfig != null &&
            candidateConfig == _activeVpnConfig &&
            !_needsVpnRebuild) {
          _tunMembers[id] = network;
          return;
        }

        if (previousFd != null) {
          detachedPrevious = true;
          await _detachAllQuietly();
        }

        final fd = establishedFd = await _startVpn(candidateConfig);
        final actual = await attachMobileTunFd(fd, tunConfig.instanceNames);
        if (actual.rejectedErrorFor(id) case final error?) {
          throw StateError(error);
        }
        if (actual.instanceNames.isEmpty) {
          throw StateError('No mobile TUN member was attached');
        }

        _tunMembers[id] = network;
        _activeVpnConfig = candidateConfig;
        _activeFd = fd;
        _attachedNames = [...actual.instanceNames];
        _needsVpnRebuild = _attachedConfigDiffers(
          actual,
          candidateConfig,
          nextMembers,
        );
      } catch (_) {
        await super.stop([id]);
        if (_tunMembers.isEmpty) {
          if (establishedFd != null || _activeVpnConfig != null) {
            await _detachAllQuietly();
          }
          await _stopVpnQuietly();
          _clearVpnState();
        } else if (establishedFd != null && previousConfig != null) {
          try {
            await _rebuildVpn(
              previousConfig,
              targetIds: previousIds,
              activeFd: establishedFd,
              activeConfig: nextConfig,
            );
          } catch (_) {
            if (_activeFd == null) {
              await _stopVpnQuietly();
              _activeVpnConfig = null;
            }
          }
        } else if (detachedPrevious && previousFd != null) {
          await _attachQuietly(previousFd, previousIds);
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

      final stopped = ids.toSet();
      for (final id in ids) {
        _tunMembers.remove(id);
      }
      _attachedNames = _attachedNames
          .where((name) => !stopped.contains(name))
          .toList();

      if (_tunMembers.isEmpty) {
        if (_activeVpnConfig != null) {
          await _detachAllQuietly();
          await _vpn.stop();
          // Keep _activeVpnConfig non-null until stop() succeeds so a later
          // retry or dispose() still releases a live VPN service.
          _clearVpnState();
        }
        return;
      }

      final tunConfig = await getMobileTunConfig(_orderedMemberIds());
      if (tunConfig.addresses.isEmpty) {
        if (_activeVpnConfig != null) {
          await _detachAllQuietly();
          await _vpn.stop();
          _clearVpnState();
        }
        return;
      }

      final nextConfig = buildAndroidVpnConfig(
        tunConfig,
        _tunMembers,
        appProxy: _appProxy(),
      );
      if (nextConfig == _activeVpnConfig && !_needsVpnRebuild) return;

      _needsVpnRebuild = true;
      await _rebuildVpn(nextConfig, targetIds: tunConfig.instanceNames);
    });
  }

  @override
  Future<void> applyAppProxy(AppProxyConfig config) => _runVpnOp(() async {
    if (_tunMembers.isEmpty) return;
    final tunConfig = await getMobileTunConfig(_orderedMemberIds());
    if (tunConfig.addresses.isEmpty) return;
    final nextConfig = buildAndroidVpnConfig(
      tunConfig,
      _tunMembers,
      appProxy: config,
    );
    if (nextConfig != _activeVpnConfig || _needsVpnRebuild) {
      await _rebuildVpn(nextConfig, targetIds: tunConfig.instanceNames);
    }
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
      unawaited(_runVpnOp(_reconcileVpn));
    }
    return infos;
  }

  /// Collects raw instance info from FFI. Overridable for tests.
  Future<Map<String, Map<String, Object?>>> readNetworkInfos() =>
      super.collectInfos();

  /// Stops TUN instances and clears VPN state after Android revokes the VPN.
  Future<void> handleVpnRevoked() {
    late final Future<void> op;
    op = _runVpnOp(() async {
      final ids = _tunMembers.keys.toList();
      _tunMembers.clear();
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
  Future<MobileTunConfig> getMobileTunConfig(List<String> ids) =>
      Isolate.run(() => native.getMobileTunConfig(ids));

  /// Attaches [fd] (or detaches when [fd] <= 0) for [ids].
  /// Overridable for tests.
  Future<MobileTunConfig> attachMobileTunFd(
    int fd, [
    List<String> ids = const [],
  ]) => Isolate.run(() => native.attachMobileTunFd(fd, ids));
}
