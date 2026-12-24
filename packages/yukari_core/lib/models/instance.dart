import 'nat_probe.dart';
import 'network.dart';
import 'peer.dart';

enum InstanceStatus { stopped, starting, running, stopping, failed, unknown }

final class Instance {
  Instance({
    required this.network,
    required this.status,
    required this.events,
    required this.myself,
    required this.peers,
    this.stunInfo,
    this.version,
    this.errorMessage,
  });

  /// The network that this instance spawned from.
  final Network network;
  final InstanceStatus status;
  final List<String> events;
  final Peer? myself;
  final List<Peer> peers;

  /// The STUN NAT info reported by this instance's local node, when present.
  final NatProbe? stunInfo;

  /// The EasyTier version running the instance, when reported by the backend.
  final String? version;

  /// The error message EasyTier reported when the instance failed, or null.
  final String? errorMessage;

  /// The members of the network: the remote peers EasyTier reports plus this
  /// device, which `peer_route_pairs` leaves out.
  int get memberCount => peers.length + (myself == null ? 0 : 1);

  factory Instance.fromJsonAndNetwork(
    Map<String, Object?> json,
    Network network,
  ) {
    final myNodeInfo = json['my_node_info'] as Map<String, Object?>?;
    final rawStunInfo = myNodeInfo?['stun_info'];
    final stunInfo = rawStunInfo is Map<String, Object?>
        ? NatProbe.fromJson(rawStunInfo)
        : null;
    final myPeer = myNodeInfo != null
        ? Peer(
            id: '${myNodeInfo['peer_id']}',
            identityType: IdentityType.admin,
            hostname: myNodeInfo['hostname'] as String,
            latency: null,
            rxBytes: 0,
            txBytes: 0,
            rxPackets: 0,
            txPackets: 0,
            secureAuthLevel: SecureAuthLevel.networkSecretConfirmed,
            protocols: const [],
            natType: stunInfo?.natType ?? Peer.natTypeOf(rawStunInfo),
            connectionType: PeerConnectionType.local,
            virtualIpv4: Peer.ipv4FromInet(myNodeInfo['virtual_ipv4']),
            virtualIpv6: Peer.ipv6FromInet(myNodeInfo['virtual_ipv6']),
          )
        : null;
    final pairs = json['peer_route_pairs'] as List<Object?>? ?? const [];
    final running = json['running'] as bool? ?? false;
    final rawError = json['error_msg'] as String?;
    final errorMessage = rawError != null && rawError.isNotEmpty
        ? rawError
        : null;

    return Instance(
      network: network,
      status: errorMessage != null
          ? InstanceStatus.failed
          : running
          ? InstanceStatus.running
          : InstanceStatus.stopped,
      events: (json['events'] as List<Object?>?)?.cast<String>() ?? [],
      myself: myPeer,
      stunInfo: stunInfo,
      version: myNodeInfo?['version'] as String?,
      errorMessage: errorMessage,
      peers: [
        for (final pair in pairs)
          if (pair case final Map<String, Object?> map
              when map['route'] is Map<String, Object?>)
            Peer.fromJson(map),
      ],
    );
  }
}
