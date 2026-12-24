import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yukari_core/models/models.dart';

void main() {
  // Captured from collect_network_infos of an instance connected to one peer.
  Map<String, Object?> collected() => jsonDecode(
    File('test/fixtures/collected_instance.json').readAsStringSync(),
  ) as Map<String, Object?>;

  test('reads peers as serialized by EasyTier', () {
    final instance = Instance.fromJsonAndNetwork(collected(), Network());

    expect(instance.status, InstanceStatus.running);
    expect(instance.events, hasLength(2));
    final peer = instance.peers.single;
    expect(peer.id, '1345173395');
    expect(peer.hostname, 'host-a');
    expect(peer.virtualIpv4, '10.144.0.1');
    expect(instance.myself!.virtualIpv4, '10.144.0.2');
    expect(instance.myself!.natType, NatType.symmetric);
    expect(peer.latency, 172);
    expect(peer.rxBytes, 1848);
    expect(peer.protocols, [NodeProtocol.tcp]);
    expect(peer.natType, NatType.symmetric);
    expect(peer.connectionType, PeerConnectionType.direct);
    // Omitted because it is the default value.
    expect(peer.secureAuthLevel, SecureAuthLevel.none);
  });

  test('counts this device with the peers EasyTier reports', () {
    final instance = Instance.fromJsonAndNetwork(collected(), Network());

    // EasyTier's peer_route_pairs lists remote peers only.
    expect(instance.peers, hasLength(1));
    expect(instance.myself, isNotNull);
    expect(instance.memberCount, 2);
  });

  test('keeps a peer EasyTier reports only a route for', () {
    final json = collected();
    final pair =
        (json['peer_route_pairs'] as List<Object?>).single
            as Map<String, Object?>;
    // A peer reached through a relay has no connection of our own: EasyTier
    // leaves `peer` out, and the relay forwards its traffic.
    pair.remove('peer');
    (pair['route'] as Map<String, Object?>)['next_hop_peer_id'] = 42;

    final instance = Instance.fromJsonAndNetwork(json, Network());

    expect(instance.peers, hasLength(1));
    final peer = instance.peers.single;
    expect(peer.hostname, 'host-a');
    expect(peer.virtualIpv4, '10.144.0.1');
    expect(peer.connectionType, PeerConnectionType.relay);
    // No connection means no latency to report and no protocols in use.
    expect(peer.latency, isNull);
    expect(peer.protocols, isEmpty);
    expect(instance.memberCount, 2);
  });

  test('counts only the reported peers when this device is unknown', () {
    final json = collected()..remove('my_node_info');

    final instance = Instance.fromJsonAndNetwork(json, Network());

    expect(instance.myself, isNull);
    expect(instance.memberCount, 1);
  });

  test('lists each protocol of a peer once, in first-seen order', () {
    final json = collected();
    final pair =
        (json['peer_route_pairs'] as List<Object?>).single
            as Map<String, Object?>;
    final peer = pair['peer'] as Map<String, Object?>;
    final connection =
        (peer['conns'] as List<Object?>).single as Map<String, Object?>;
    // EasyTier reports one connection per tunnel, so the same type repeats.
    peer['conns'] = <Map<String, Object?>>[
      for (var index = 0; index < 3; index++)
        {
          ...connection,
          'tunnel': {'tunnel_type': 'tcp'},
        },
      {
        ...connection,
        'tunnel': {'tunnel_type': 'quic'},
      },
    ];

    final parsed = Instance.fromJsonAndNetwork(json, Network()).peers.single;

    expect(parsed.protocols, [NodeProtocol.tcp, NodeProtocol.quic]);
  });

  test('reads enums by name or number', () {
    final json = collected();
    final pair =
        (json['peer_route_pairs'] as List<Object?>).single
            as Map<String, Object?>;
    final conn =
        ((pair['peer'] as Map<String, Object?>)['conns'] as List<Object?>)
                .single
            as Map<String, Object?>;
    conn['secure_auth_level'] = 'NetworkSecretConfirmed';
    conn['peer_identity_type'] = 2;

    final peer = Instance.fromJsonAndNetwork(json, Network()).peers.single;
    expect(peer.secureAuthLevel, SecureAuthLevel.networkSecretConfirmed);
    expect(peer.identityType, IdentityType.sharedNode);
  });

  test('reads virtual IPv6 addresses and UDP FEC stats', () {
    final json = collected();
    final myNodeInfo = json['my_node_info'] as Map<String, Object?>;
    myNodeInfo['virtual_ipv6'] = {
      'address': {
        'part1': 0xfd6b8c2d,
        'part2': 0x91e40000,
        'part3': 0,
        'part4': 2,
      },
      'network_length': 64,
    };
    final pair =
        (json['peer_route_pairs'] as List<Object?>).single
            as Map<String, Object?>;
    (pair['route'] as Map<String, Object?>)['ipv6_addr'] = {
      'address': {
        'part1': 0xfd6b8c2d,
        'part2': 0x91e40000,
        'part3': 0,
        'part4': 1,
      },
      'network_length': 64,
    };
    final peerMap = pair['peer'] as Map<String, Object?>;
    final conn =
        (peerMap['conns'] as List<Object?>).single as Map<String, Object?>;
    conn['fec'] = {'active': true, 'recovered': '14'};

    final instance = Instance.fromJsonAndNetwork(json, Network());
    expect(instance.myself!.virtualIpv6, 'fd6b:8c2d:91e4::2');
    final peer = instance.peers.single;
    expect(peer.virtualIpv6, 'fd6b:8c2d:91e4::1');
    expect(peer.fecActive, isTrue);
    expect(peer.fecRecovered, 14);
  });

  test('preserves error_msg on failed instances and nulls empty ones', () {
    final failedJson = collected()..['error_msg'] = 'Address already in use';
    final failed = Instance.fromJsonAndNetwork(failedJson, Network());
    expect(failed.status, InstanceStatus.failed);
    expect(failed.errorMessage, 'Address already in use');

    final emptyJson = collected()..['error_msg'] = '';
    final ok = Instance.fromJsonAndNetwork(emptyJson, Network());
    expect(ok.status, InstanceStatus.running);
    expect(ok.errorMessage, isNull);
  });

  test('reads noise_remote_static_pubkey from peer connections', () {
    final bytes = List<int>.generate(32, (i) => i + 5);
    final expected = base64.encode(bytes);
    final json = collected();
    final pair =
        (json['peer_route_pairs'] as List<Object?>).single
            as Map<String, Object?>;
    final conn =
        ((pair['peer'] as Map<String, Object?>)['conns'] as List<Object?>)
                .single
            as Map<String, Object?>;
    conn['noise_remote_static_pubkey'] = bytes;

    final instance = Instance.fromJsonAndNetwork(json, Network());
    expect(instance.peers.single.remotePublicKey, expected);
    expect(instance.myself!.remotePublicKey, isNull);
  });
}
