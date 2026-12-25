import 'dart:async';
import 'dart:io';

import 'package:json_rpc_2/json_rpc_2.dart' show Parameters, RpcException;
import 'package:path/path.dart' as p;

import '../backend/backend.dart';
import '../backend/ipc/ipc_server.dart';
import '../backend/service_version.dart';
import '../models/models.dart';
import '../storage/app_proxy_store.dart';
import '../storage/network_store.dart';
import '../system/app_proxy_android.dart';
import '../system/magic_dns.dart';
import '../system/magic_dns_auto.dart';
import '../system/udp_broadcast_relay.dart';
import '../utils/dns_name.dart';
import '../utils/network_config_patch.dart';
import 'network_policy.dart';

/// The background service: serves [backend] to the app over IPC and starts
/// the networks marked [Network.autoStart] when it comes up.
///
/// It also configures the system DNS for platforms EasyTier cannot configure
/// itself (the Android root service): Windows and Linux are handled natively by
/// EasyTier. Networks are read from [store], which the app owns; the service
/// never writes it and only starts networks saved there.
final class ServiceDaemon {
  ServiceDaemon({
    required this.store,
    required this.backend,
    AppProxyStore? appProxyStore,
    AppProxyRouting? appProxyRouting,
    MagicDnsSetup? magicDns,
    MagicDnsPlatform? dnsPlatform,
    UdpBroadcastRelaySetup? udpBroadcastRelay,
    this.log = _log,
  }) : assert(store.readOnly, 'The service must not write the network store'),
       assert(
         appProxyStore == null || appProxyStore.readOnly,
         'The service must not write the app proxy store',
       ),
       appProxyStore =
           appProxyStore ??
           AppProxyStore.inDirectory(
             p.dirname(store.file.path),
             readOnly: true,
           ),
       appProxyRouting =
           appProxyRouting ??
           (dnsPlatform == MagicDnsPlatform.android
               ? AndroidAppProxyRouting()
               : const NoopAppProxyRouting()),
       _dnsPlatform = dnsPlatform {
    this.magicDns =
        magicDns ??
        MagicDnsAuto(
          system: MagicDnsSystem(platform: dnsPlatform),
          assignedAddress: _assignedAddress,
        );
    this.udpBroadcastRelay =
        udpBroadcastRelay ??
        UdpBroadcastRelayAuto(assignedAddress: _assignedAddress, log: log);
  }

  final NetworkStore store;
  final AppProxyStore appProxyStore;
  final AppProxyRouting appProxyRouting;
  final NetworkBackend backend;
  final MagicDnsPlatform? _dnsPlatform;

  /// The system DNS and broadcast relay setups still running, keyed by id.
  late final MagicDnsSetup magicDns;
  late final UdpBroadcastRelaySetup udpBroadcastRelay;
  final _relayStarts = <String, Object>{};
  final _dnsStarts = <String, Object>{};
  final _runningConfigs = <String, Network>{};
  final _idOps = <String, Future<void>>{};
  bool _shuttingDown = false;
  final void Function(String message) log;
  StreamSubscription<void>? _changesSubscription;
  IpcServer? _server;

  /// Serves the app on [socket], admitting peers that [admits] lets in and
  /// that present [token], then starts the networks marked to start on boot.
  Future<void> start(
    ServerSocket socket, {
    String? token,
    bool Function(Socket peer)? admits,
  }) async {
    _server = IpcServer(
      socket,
      methods: _methods,
      token: token,
      admits: admits,
    );
    _changesSubscription = backend.instanceChanges.listen(
      (_) => _server?.broadcastNotification('instanceChanges'),
    );
    log('Serving on ${socket.address.address}');
    await _recoverSystemDnsSafely();
    await _applyAppProxySafely();
    await _autoStart();
  }

  /// Stops serving, reverts the DNS it configured, and stops every instance.
  Future<void> stop() async {
    _shuttingDown = true;
    await _changesSubscription?.cancel();
    _changesSubscription = null;
    await _server?.close();
    _relayStarts.clear();
    _dnsStarts.clear();
    _runningConfigs.clear();
    await _stopBroadcastRelays();
    await _revertAllDns();
    await _revertAppProxy();
    await backend.dispose();
    log('Stopped');
  }

  Future<void> _autoStart() async {
    for (final MapEntry(:key, :value) in (await _savedNetworks()).entries) {
      if (!value.autoStart) continue;
      try {
        await _launch(key, value);
      } catch (error) {
        log('Could not start ${value.networkName}: $error');
      }
    }
  }

  Map<String, IpcMethod> get _methods => {
    'version': (_) => serviceVersion,
    'collect': (_) => backend.collectInfos(),
    'collectInstanceInfo': (params) =>
        backend.collectInstanceInfo(params['id'].asString),
    'drainInstanceEvents': _drainInstanceEvents,
    'start': (params) => _start(params['id'].asString),
    'patch': (params) => _patch(params['id'].asString),
    'stop': (params) => _stop(_ids(params)),
    'getAclStats': (params) => _getAclStats(params['id'].asString),
    'probeNat': _probeNat,
    'reloadAppProxy': (_) => _reloadAppProxy(),
    'setLogLevel': _setLogLevel,
    'drainRuntimeLogs': _drainRuntimeLogs,
  };

  Future<void> _setLogLevel(Parameters params) async {
    final rawLevel = params['level'].asString;
    final level = RuntimeLogLevel.tryParse(rawLevel);
    if (level == null) {
      throw RpcException.invalidParams('Invalid log level: $rawLevel');
    }
    await backend.setLogLevel(level);
  }

  (int, int) _drainParams(Parameters params) {
    final rawAfterSeq = params['afterSeq'].valueOr(0);
    final rawLimit = params['limit'].valueOr(200);
    if (rawAfterSeq is! int || rawAfterSeq < 0) {
      throw RpcException.invalidParams(
        'afterSeq must be a non-negative integer',
      );
    }
    if (rawLimit is! int || rawLimit < 0) {
      throw RpcException.invalidParams('limit must be a non-negative integer');
    }
    return (rawAfterSeq, rawLimit);
  }

  Future<Map<String, Object?>> _drainRuntimeLogs(Parameters params) async {
    final (afterSeq, limit) = _drainParams(params);
    return (await backend.drainRuntimeLogs(
      afterSeq: afterSeq,
      limit: limit,
    )).toJson();
  }

  Future<Map<String, Object?>?> _drainInstanceEvents(Parameters params) async {
    final id = params['id'].asString;
    final (afterSeq, limit) = _drainParams(params);
    return (await backend.drainInstanceEvents(
      id,
      afterSeq: afterSeq,
      limit: limit,
    ))?.toJson();
  }

  Future<void> _recoverSystemDnsSafely() async {
    if (!Platform.isLinux || _dnsPlatform == MagicDnsPlatform.android) return;
    try {
      await backend.recoverSystemDns();
    } catch (error) {
      log('Could not recover system DNS: $error');
    }
  }

  Future<void> _applyAppProxySafely() async {
    try {
      await _reloadAppProxy();
    } catch (error) {
      log('Could not apply app proxy routing: $error');
    }
  }

  Future<Map<String, Object?>?> _getAclStats(String id) async =>
      (await backend.getAclStats(id))?.toJson();

  Future<Map<String, Object?>> _probeNat(Parameters params) async {
    final udpServers = _optionalStringList(params, 'udpServers');
    final tcpServers = _optionalStringList(params, 'tcpServers');
    final rawTimeout = params['timeoutMs'].valueOr(10000);
    if (rawTimeout is! int || rawTimeout <= 0) {
      throw RpcException.invalidParams('timeoutMs must be a positive integer');
    }
    final probe = await backend.probeNat(
      udpServers: udpServers,
      tcpServers: tcpServers,
      timeout: Duration(milliseconds: rawTimeout),
    );
    return probe.toJson();
  }

  List<String> _optionalStringList(Parameters params, String key) {
    final raw = params[key].valueOr(const <Object?>[]);
    if (raw is! List<Object?> || raw.any((item) => item is! String)) {
      throw RpcException.invalidParams('$key must be a list of strings');
    }
    return raw.cast<String>();
  }

  Future<void> _reloadAppProxy() async {
    final config = await appProxyStore.load();
    await appProxyRouting.apply(config);
  }

  Future<void> _revertAppProxy() async {
    try {
      await appProxyRouting.revert();
    } catch (error) {
      log('Could not revert app proxy routing: $error');
    }
  }

  Future<T> _forId<T>(String id, Future<T> Function() action) {
    final previous = _idOps[id] ?? Future<void>.value();
    final next = previous.then((_) => action(), onError: (_) => action());
    final guard = next.then<void>((_) {}, onError: (_) {});
    _idOps[id] = guard;
    return next.whenComplete(() {
      if (identical(_idOps[id], guard)) _idOps.remove(id);
    });
  }

  Future<T> _forIds<T>(List<String> ids, Future<T> Function() action) {
    final unique = ids.toSet().toList(growable: false);
    if (unique.isEmpty) return action();
    final previous = Future.wait([for (final id in unique) ?_idOps[id]]);
    final next = previous.then((_) => action(), onError: (_) => action());
    final guard = next.then<void>((_) {}, onError: (_) {});
    for (final id in unique) {
      _idOps[id] = guard;
    }
    return next.whenComplete(() {
      for (final id in unique) {
        if (identical(_idOps[id], guard)) _idOps.remove(id);
      }
    });
  }

  Future<void> _start(String id) => _forId(id, () async {
    // Read afresh: the app saves edits right before starting a network.
    final network = (await _savedNetworks())[id];
    if (network == null) {
      throw RpcException.invalidParams('Network $id is not saved');
    }
    await _launch(id, network);
  });

  Future<void> _patch(String id) => _forId(id, () async {
    final next = (await _savedNetworks())[id];
    if (next == null) {
      throw RpcException.invalidParams('Network $id is not saved');
    }
    if (privilegedSetting(next) case final reason?) {
      throw RpcException.invalidParams(
        'The service will not patch ${next.networkName}: $reason',
      );
    }
    final previous = _runningConfigs[id];
    if (previous == null) {
      throw RpcException.invalidParams('Network $id is not running');
    }
    final plan = planNetworkConfigPatch(previous, next);
    switch (plan.kind) {
      case NetworkApplyKind.none:
        return;
      case NetworkApplyKind.restartRequired:
        throw RpcException.invalidParams(
          'Network $id requires a restart to apply these changes',
        );
      case NetworkApplyKind.localOnly:
        _runningConfigs[id] = next.copy();
        return;
      case NetworkApplyKind.hotPatch:
        await backend.patchConfig(id, previous, next);
        _runningConfigs[id] = next.copy();
        if (magicDns.appliesTo(next) && _magicDnsZonesChanged(previous, next)) {
          await _revertDns(id);
          _startDns(id, next);
        }
        log('Patched ${next.networkName}');
    }
  });

  bool _magicDnsZonesChanged(Network previous, Network next) {
    final prevZones = {
      for (final zone in previous.magicDnsZones) normalizeDnsName(zone),
    };
    final nextZones = {
      for (final zone in next.magicDnsZones) normalizeDnsName(zone),
    };
    return prevZones.length != nextZones.length ||
        !prevZones.containsAll(nextZones);
  }

  /// Runs [network] as [id], unless it sets what root must not do for the
  /// user; see [privilegedSetting].
  Future<void> _launch(String id, Network network) async {
    if (privilegedSetting(network) case final reason?) {
      throw RpcException.invalidParams(
        'The service will not run ${network.networkName}: $reason',
      );
    }
    await backend.start(id, network);
    _runningConfigs[id] = network.copy();
    _startDns(id, network);
    unawaited(_startBroadcastRelay(id, network));
    log('Started ${network.networkName}');
  }

  /// Clears relay and DNS state while the TUN devices still exist.
  Future<void> _stop(List<String> ids) => _forIds(ids, () async {
    for (final id in ids) {
      if (_relayStarts.remove(id) != null) {
        await _stopBroadcastRelays(id);
      }
      _dnsStarts.remove(id);
      await _revertDns(id);
    }
    await backend.stop(ids);
    for (final id in ids) {
      _runningConfigs.remove(id);
    }
  });

  Future<void> _startBroadcastRelay(String id, Network network) async {
    if (_shuttingDown || !udpBroadcastRelay.appliesTo(network)) {
      _relayStarts.remove(id);
      await _stopBroadcastRelays(id);
      return;
    }
    final token = _relayStarts[id] = Object();
    try {
      final interface = await udpBroadcastRelay.start(id, network);
      if (_relayStarts[id] == token) {
        if (interface != null) {
          log(
            'UDP broadcast relay set up for ${network.networkName} on $interface',
          );
        } else {
          _relayStarts.remove(id);
        }
      } else if (!_relayStarts.containsKey(id)) {
        await _stopBroadcastRelays(id);
      }
    } catch (error) {
      if (_relayStarts[id] == token) _relayStarts.remove(id);
      log(
        'Could not start UDP broadcast relay for ${network.networkName}: $error',
      );
    }
  }

  Future<void> _stopBroadcastRelays([String? id]) async {
    try {
      if (id == null) {
        await udpBroadcastRelay.stopAll();
      } else {
        await udpBroadcastRelay.stop(id);
      }
    } catch (error) {
      log('Could not stop UDP broadcast relay: $error');
    }
  }

  /// Sets the DNS up in the background: waiting for a TUN device that is still
  /// coming up (or never comes) must not hold up the app's start request or
  /// the networks started after it.
  void _startDns(String id, Network network) {
    if (_shuttingDown || !magicDns.appliesTo(network)) {
      if (_dnsStarts.remove(id) != null) unawaited(_revertDns(id));
      return;
    }
    final token = _dnsStarts[id] = Object();
    unawaited(_applyDns(id, network, token));
  }

  Future<void> _applyDns(String id, Network network, Object token) async {
    try {
      final interface = await magicDns.start(id, network);
      if (_dnsStarts[id] == token && !_shuttingDown) {
        if (interface != null) {
          log('Magic DNS set up for ${network.networkName} on $interface');
        } else {
          _dnsStarts.remove(id);
        }
      } else if (!_dnsStarts.containsKey(id) || _shuttingDown) {
        // The network or service stopped while its interface was coming up.
        await _revertDns(id);
      }
    } catch (error) {
      if (_dnsStarts[id] == token) _dnsStarts.remove(id);
      log('Could not set Magic DNS up for ${network.networkName}: $error');
    }
  }

  Future<void> _revertDns(String id) async {
    try {
      await magicDns.revert(id);
    } catch (error) {
      log('Could not revert Magic DNS for $id: $error');
    }
  }

  Future<void> _revertAllDns() async {
    try {
      await magicDns.revertAll();
    } catch (error) {
      log('Could not revert Magic DNS: $error');
    }
  }

  /// The virtual address EasyTier assigned to the instance running as [id].
  ///
  /// A network configured for DHCP carries no address of its own, so Magic DNS
  /// asks the running instance. Null when the collection fails: a setup then
  /// finds no interface and waits, rather than breaking the network's start.
  Future<String?> _assignedAddress(String id) async {
    try {
      final info = await backend.collectInstanceInfo(id);
      if (info == null) return null;
      final myNodeInfo = info['my_node_info'] as Map<String, Object?>?;
      if (myNodeInfo == null) return null;
      return Peer.ipv4FromInet(myNodeInfo['virtual_ipv4']) ??
          Peer.ipv6FromInet(myNodeInfo['virtual_ipv6']);
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, Network>> _savedNetworks() async {
    try {
      return await store.load();
    } catch (error) {
      log('Could not read ${store.file.path}: $error');
      return const {};
    }
  }

  static List<String> _ids(Parameters params) => [
    for (final id in params['ids'].asList)
      if (id is String)
        id
      else
        throw RpcException.invalidParams('Instance ids must be strings'),
  ];
}

void _log(String message) => stderr.writeln(message);
