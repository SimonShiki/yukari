import '../models/instance.dart';
import '../models/network.dart';
import '../models/peer.dart';
import 'redacted_network.dart';

/// Converts microseconds latency reported by EasyTier into milliseconds.
double? latencyUsToMs(int? latencyUs) => latencyUs == null
    ? null
    : double.parse((latencyUs / 1000.0).toStringAsFixed(3));

/// Read-only view of a remote peer.
final class PeerView {
  const PeerView({
    required this.peerId,
    required this.hostname,
    required this.connectionType,
    required this.latencyMs,
    required this.protocols,
    required this.natType,
    required this.virtualIpv4,
    required this.virtualIpv6,
    required this.rxBytes,
    required this.txBytes,
    required this.fecActive,
    required this.fecRecovered,
  });

  factory PeerView.fromPeer(Peer peer) => PeerView(
    peerId: peer.id,
    hostname: peer.hostname,
    connectionType: peer.connectionType.name,
    latencyMs: latencyUsToMs(peer.latency),
    protocols: [for (final p in peer.protocols) p.name],
    natType: peer.natType.name,
    virtualIpv4: peer.virtualIpv4,
    virtualIpv6: peer.virtualIpv6,
    rxBytes: peer.rxBytes,
    txBytes: peer.txBytes,
    fecActive: peer.fecActive,
    fecRecovered: peer.fecRecovered,
  );

  final String peerId;
  final String hostname;
  final String connectionType;
  final double? latencyMs;
  final List<String> protocols;
  final String natType;
  final String? virtualIpv4;
  final String? virtualIpv6;
  final int rxBytes;
  final int txBytes;
  final bool fecActive;
  final int fecRecovered;

  Map<String, Object?> toJson() => {
    'peerId': peerId,
    'hostname': hostname,
    'connectionType': connectionType,
    'latencyMs': latencyMs,
    'protocols': protocols,
    'natType': natType,
    'virtualIpv4': virtualIpv4,
    'virtualIpv6': virtualIpv6,
    'rxBytes': rxBytes,
    'txBytes': txBytes,
    'fecActive': fecActive,
    'fecRecovered': fecRecovered,
  };
}

/// Summary row for a saved network and its optional running instance.
final class NetworkListItemView {
  const NetworkListItemView({
    required this.id,
    required this.networkName,
    required this.status,
    required this.memberCount,
    required this.autoStart,
    required this.hasSecret,
  });

  factory NetworkListItemView.fromEntry(
    String id,
    Network network,
    Instance? instance,
  ) => NetworkListItemView(
    id: id,
    networkName: network.networkName,
    status: (instance?.status ?? InstanceStatus.stopped).name,
    memberCount: instance?.memberCount ?? 0,
    autoStart: network.autoStart,
    hasSecret:
        network.networkSecret != null && network.networkSecret!.isNotEmpty,
  );

  final String id;
  final String networkName;
  final String status;
  final int memberCount;
  final bool autoStart;
  final bool hasSecret;

  Map<String, Object?> toJson() => {
    'id': id,
    'networkName': networkName,
    'status': status,
    'memberCount': memberCount,
    'autoStart': autoStart,
    'hasSecret': hasSecret,
  };
}

/// Detailed redacted view of a saved network and its runtime state.
final class NetworkInspectView {
  const NetworkInspectView({
    required this.id,
    required this.networkName,
    required this.status,
    required this.autoStart,
    required this.hasSecret,
    required this.version,
    required this.errorMessage,
    required this.memberCount,
    required this.localVirtualIpv4,
    required this.localVirtualIpv6,
    required this.localNatType,
    required this.myself,
    required this.peers,
    required this.proxyNetworks,
    required this.portForwards,
    required this.events,
    required this.config,
  });

  factory NetworkInspectView.fromEntry(
    String id,
    Network network,
    Instance? instance, {
    bool includeEvents = true,
    int maxEvents = 20,
  }) {
    final rawEvents = instance?.events ?? const <String>[];
    final List<String> events;
    if (!includeEvents || maxEvents <= 0 || rawEvents.isEmpty) {
      events = const [];
    } else if (rawEvents.length <= maxEvents) {
      events = List<String>.from(rawEvents);
    } else {
      events = rawEvents.sublist(rawEvents.length - maxEvents);
    }

    return NetworkInspectView(
      id: id,
      networkName: network.networkName,
      status: (instance?.status ?? InstanceStatus.stopped).name,
      autoStart: network.autoStart,
      hasSecret:
          network.networkSecret != null && network.networkSecret!.isNotEmpty,
      version: instance?.version,
      errorMessage: instance?.errorMessage,
      memberCount: instance?.memberCount ?? 0,
      localVirtualIpv4: instance?.myself?.virtualIpv4,
      localVirtualIpv6: instance?.myself?.virtualIpv6,
      localNatType: instance?.myself?.natType.name,
      myself: instance?.myself == null
          ? null
          : PeerView.fromPeer(instance!.myself!),
      peers: [
        for (final peer in instance?.peers ?? const <Peer>[])
          PeerView.fromPeer(peer),
      ],
      proxyNetworks: [for (final p in network.proxyNetworks) p.toJson()],
      portForwards: [for (final f in network.portForwards) f.toJson()],
      events: events,
      config: redactNetworkJson(network),
    );
  }

  final String id;
  final String networkName;
  final String status;
  final bool autoStart;
  final bool hasSecret;
  final String? version;
  final String? errorMessage;
  final int memberCount;
  final String? localVirtualIpv4;
  final String? localVirtualIpv6;
  final String? localNatType;
  final PeerView? myself;
  final List<PeerView> peers;
  final List<Map<String, dynamic>> proxyNetworks;
  final List<Map<String, dynamic>> portForwards;
  final List<String> events;
  final Map<String, Object?> config;

  Map<String, Object?> toJson() => {
    'id': id,
    'networkName': networkName,
    'status': status,
    'autoStart': autoStart,
    'hasSecret': hasSecret,
    'version': version,
    'errorMessage': errorMessage,
    'memberCount': memberCount,
    'localVirtualIpv4': localVirtualIpv4,
    'localVirtualIpv6': localVirtualIpv6,
    'localNatType': localNatType,
    'myself': myself?.toJson(),
    'peers': [for (final p in peers) p.toJson()],
    'proxyNetworks': proxyNetworks,
    'portForwards': portForwards,
    'events': events,
    'config': config,
  };
}

/// Overall service status and saved network summary.
final class ServiceStatusView {
  const ServiceStatusView({
    required this.reachable,
    required this.serviceVersion,
    required this.expectedServiceVersion,
    required this.dataDir,
    required this.savedNetworkCount,
    required this.runningInstanceCount,
    required this.failedInstanceCount,
    required this.networks,
    this.error,
  });

  final bool reachable;
  final int? serviceVersion;
  final int expectedServiceVersion;
  final String dataDir;
  final int savedNetworkCount;
  final int runningInstanceCount;
  final int failedInstanceCount;
  final List<NetworkListItemView> networks;
  final String? error;

  Map<String, Object?> toJson() => {
    'reachable': reachable,
    'serviceVersion': serviceVersion,
    'expectedServiceVersion': expectedServiceVersion,
    'dataDir': dataDir,
    'savedNetworkCount': savedNetworkCount,
    'runningInstanceCount': runningInstanceCount,
    'failedInstanceCount': failedInstanceCount,
    'networks': [for (final n in networks) n.toJson()],
    if (error != null) 'error': error,
  };
}
