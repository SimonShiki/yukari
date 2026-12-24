import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yukari_core/models/acl.dart';
import 'package:yukari_core/models/bookmark.dart';
import 'package:yukari_core/models/network.dart';
import 'package:yukari_core/models/network_components.dart';
import 'package:yukari_core/models/network_flags.dart';
import 'package:yukari_core/models/node.dart';
import 'package:yukari/share/share_configs.dart';
import 'package:yukari/share/share_document.dart';
import 'package:yukari/share/share_masking.dart';
import 'package:yukari/share/share_options.dart';
import 'package:yukari/share/share_self_peer.dart';

import 'share_fixture.dart';

/// A network whose local-only values are all recognisable sentinels.
Network sentinelNetwork() => Network()
  ..networkName = 'alpha'
  ..networkSecret = ' s3cret '
  ..hostname = 'SENTINEL-hostname'
  ..ipv4 = '10.SENTINEL.0.7'
  ..ipv6 = 'SENTINEL::1'
  ..listeners = ['tcp://SENTINEL-listener.example.com:11010']
  ..mappedListeners = [Uri.parse('udp://SENTINEL-mapped.example.com:11010')]
  ..exitNodes = ['SENTINEL-exit']
  ..routes = ['SENTINEL-route']
  ..socks5Proxy = Uri.parse('socks5://SENTINEL-proxy.example.com:1080')
  ..credentialFile = 'SENTINEL-credentials.json'
  ..acl = AclConfig(
    group: AclGroupInfo(
      declares: [
        AclGroupIdentity(
          groupName: 'SENTINEL-group',
          groupSecret: 'SENTINEL-group-secret',
        ),
      ],
      members: ['SENTINEL-group'],
    ),
    chains: [
      AclChain(
        name: 'SENTINEL-chain',
        chainType: AclChainType.inbound,
        rules: [
          AclRule(
            name: 'SENTINEL-rule',
            action: AclAction.allow,
            protocol: AclProtocol.tcp,
          ),
        ],
      ),
    ],
  )
  ..additionalConfiguration = {'SENTINEL-config': 1}
  ..createdAt = DateTime.utc(2020)
  ..flags = (NetworkFlags()..deviceName = 'SENTINEL-device')
  ..nodes = [
    Node(
      url: Uri.parse('tcp://relay.example.com/x')
          .replace(scheme: 'tcp', port: 11010),
      publicKey: 'public-key',
      name: 'SENTINEL-node-id',
    ),
    Node(
      url: Uri(scheme: 'wss', host: 'other.example.com', port: 443),
      name: 'SENTINEL-node-2',
    ),
  ];

void main() {
  test('shares only a network name, secret and peers', () {
    final document = shareNetwork(sentinelNetwork());

    expect(document.kind, ShareKind.network);
    expect(document.name, 'alpha');
    expect(document.secret, 's3cret');
    expect(document.peers.map((peer) => peer.address), [
      'tcp://relay.example.com:11010/x',
      'wss://other.example.com:443',
    ]);
    expect(document.peers.first.url.scheme, 'tcp');
    expect(document.peers.first.publicKey, 'public-key');
    expect(document.peers.first.url.path, '/x');
    expect(document.peers.last.url.path, isEmpty);
    expect(document.encode(), isNot(contains('SENTINEL')));
  });

  test('treats a blank network secret as absent', () {
    final document = shareNetwork(
      Network()
        ..networkSecret = '   '
        ..nodes = [
          Node(
            url: Uri(scheme: 'tcp', host: 'relay.example.com', port: 11010),
            name: 'peer',
          ),
        ],
    );

    expect(document.hasSecret, isFalse);
  });

  test('refuses to share a network without peers', () {
    expect(() => shareNetwork(Network()), throwsStateError);
  });

  test('shares a bookmark node under its name, without its annotations', () {
    final bookmark = Bookmark(
      id: 'SENTINEL-bookmark-id',
      node: Node(
        url: Uri(scheme: 'tcp', host: 'relay.example.com', port: 11010),
        publicKey: 'public-key',
        name: 'SENTINEL-node-id',
      ),
      name: ' Relay One ',
      description: 'SENTINEL-description',
      category: 'SENTINEL-category',
      tags: ['SENTINEL-tag'],
      extensions: const {'SENTINEL-extension': true},
    );

    final document = shareBookmark(bookmark);

    expect(document.kind, ShareKind.node);
    expect(document.name, 'Relay One');
    expect(document.peers.single.address, 'tcp://relay.example.com:11010');
    expect(document.peers.single.publicKey, 'public-key');
    expect(document.encode(), isNot(contains('SENTINEL')));
  });

  test('treats a blank bookmark name as absent', () {
    final document = shareBookmark(
      Bookmark(
        id: 'b1',
        node: Node(
          url: Uri(scheme: 'tcp', host: 'relay.example.com', port: 11010),
          name: 'relay',
        ),
        name: '   ',
      ),
    );

    expect(document.name, isNull);
    expect(document.toJson().containsKey('name'), isFalse);
  });

  test('clamps an over-long bookmark name, so its node stays shareable', () {
    final document = shareBookmark(
      Bookmark(
        id: 'b1',
        node: Node(
          url: Uri(scheme: 'tcp', host: 'relay.example.com', port: 11010),
          name: 'relay',
        ),
        name: 'n' * (shareMaxNameLength + 40),
      ),
    );

    expect(document.name, hasLength(shareMaxNameLength));
    // The receiver accepts the clamped name, so the sender shares the node
    // instead of reporting it unsupported.
    expect(
      ShareDocument.decode(document.encode()).name,
      hasLength(shareMaxNameLength),
    );
  });

  test('clamps a name without splitting a surrogate pair', () {
    final document = shareBookmark(
      Bookmark(
        id: 'b1',
        node: Node(
          url: Uri(scheme: 'tcp', host: 'relay.example.com', port: 11010),
          name: 'relay',
        ),
        // The 128th code unit is the high half of the emoji, so the clamp must
        // step back one or the name would end mid-character.
        name: '${'n' * (shareMaxNameLength - 1)}😀',
      ),
    );

    expect(document.name, 'n' * (shareMaxNameLength - 1));
    expect(ShareDocument.decode(document.encode()).name, document.name);
  });

  test('a shared bookmark keeps its name through the wire', () {
    final bookmark = Bookmark(
      id: 'b1',
      node: Node(
        url: Uri(scheme: 'tcp', host: 'relay.example.com', port: 11010),
        name: 'relay',
      ),
      name: 'Relay One',
    );

    final imported = bookmarkFromShare(
      ShareDocument.decode(shareBookmark(bookmark).encode()),
      id: 'new-bookmark-id',
    );

    expect(imported.name, 'Relay One');
    expect(imported.address, 'tcp://relay.example.com:11010');
  });

  test('shares an authority-relative peer path', () {
    final bookmark = Bookmark(
      id: 'b1',
      node: Node(
        url: Uri.parse('wss://relay.example.com/ws')
            .replace(scheme: 'wss', port: 443),
        name: 'relay',
      ),
    );

    final document = shareBookmark(bookmark);
    final peer = document.peers.single;

    expect(peer.url.host, 'relay.example.com');
    expect(peer.url.port, 443);
    expect(peer.url.path, '/ws');

    final imported = bookmarkFromShare(
      ShareDocument.decode(document.encode()),
      id: 'new-bookmark-id',
    );

    expect(imported.node.url.userInfo, isEmpty);
    expect(imported.node.url, Uri.parse('wss://relay.example.com:443/ws'));
  });

  test('refuses a node whose address carries credentials', () {
    final node = Node(
      url: Uri.parse('wss://user:pass@relay.example.com/ws')
          .replace(scheme: 'wss', port: 443),
      name: 'relay',
    );

    expect(() => sharedPeer(node), throwsStateError);
    expect(
      () => shareBookmark(Bookmark(id: 'b1', node: node)),
      throwsStateError,
    );
    expect(() => shareNetwork(Network()..nodes = [node]), throwsStateError);
  });

  test('keeps a shared peer path when importing', () {
    final network = networkFromShare(
      ShareDocument(
        kind: ShareKind.network,
        name: 'alpha',
        peers: [
          SharedPeer(
            url: Uri(
              scheme: 'wss',
              host: 'relay.example.com',
              port: 443,
              path: '/ws',
            ),
          ),
        ],
      ),
      takenNames: [],
    );

    expect(
      network.nodes.single.url,
      Uri.parse('wss://relay.example.com:443/ws'),
    );
  });

  test('builds a fresh local network from a shared one', () {
    final network = networkFromShare(sharedNetworkDocument(), takenNames: []);

    expect(network.networkName, 'alpha');
    expect(network.networkSecret, 's3cret');
    expect(network.dhcp, isTrue);
    expect(network.nodes.map((node) => node.name), [
      'tcp://relay.example.com:11010',
      'wss://[::1]:443',
    ]);
    expect(network.nodes.first.url, Uri.parse('tcp://relay.example.com:11010'));
    expect(network.nodes.first.url.port, 11010);
    expect(network.nodes.first.url.scheme, 'tcp');
    expect(network.nodes.first.publicKey, 'public-key');
    expect(network.hostname, isNull);
    expect(network.listeners, isEmpty);
    expect(network.acl, isNull);
    expect(network.credentialFile, isNull);
  });

  test('numbers a network name that is already taken', () {
    String nameFor(List<String> takenNames) => networkFromShare(
      sharedNetworkDocument(),
      takenNames: takenNames,
    ).networkName;

    expect(nameFor([]), 'alpha');
    expect(nameFor(['alpha']), 'alpha (2)');
    expect(nameFor(['alpha', 'alpha (2)']), 'alpha (3)');
    expect(nameFor(['beta', 'alpha (2)']), 'alpha');
  });

  test('rejects a document of the wrong kind', () {
    expect(
      () => networkFromShare(sharedNodeDocument(), takenNames: []),
      throwsArgumentError,
    );
    expect(
      () => bookmarkFromShare(sharedNetworkDocument(), id: 'new-bookmark-id'),
      throwsArgumentError,
    );
  });

  test('builds a fresh local bookmark from a shared node', () {
    final bookmark = bookmarkFromShare(
      sharedNodeDocument(),
      id: 'new-bookmark-id',
    );

    expect(bookmark.id, 'new-bookmark-id');
    expect(bookmark.name, 'relay.example.com');
    expect(bookmark.address, 'quic://relay.example.com:11010');
    expect(bookmark.node.name, 'quic://relay.example.com:11010');
    expect(bookmark.node.url, Uri.parse('quic://relay.example.com:11010'));
    expect(bookmark.node.url.scheme, 'quic');
    expect(bookmark.node.publicKey, 'public-key');
  });

  test('builds a fresh local bookmark under the shared node name', () {
    final bookmark = bookmarkFromShare(
      sharedNodeDocument(name: 'Relay One'),
      id: 'new-bookmark-id',
    );

    expect(bookmark.name, 'Relay One');
    expect(bookmark.address, 'quic://relay.example.com:11010');
    expect(bookmark.node.name, 'quic://relay.example.com:11010');
  });

  test('offers this device from the mapped listener before the local one', () {
    final peer = selfPeersForShare(
      listenerNetwork(
        mapped: [Uri.parse('udp://198.51.100.7:11010')],
        local: ['tcp://198.51.100.8:11010'],
      ),
    ).firstOrNull;

    expect(peer?.address, 'udp://198.51.100.7:11010');
    expect(peer?.url.scheme, 'udp');
    expect(peer?.publicKey, isNull);
  });

  test('uses the first dialable listener URL', () {
    final peer = selfPeersForShare(
      listenerNetwork(
        mapped: [Uri.parse('tcp://198.51.100.7:11010')],
        local: [
          'udp://198.51.100.7:11010',
          'tcp://198.51.100.7:11010',
          'wss://198.51.100.9:443',
        ],
      ),
    ).firstOrNull;

    expect(peer?.address, 'tcp://198.51.100.7:11010');
    expect(peer?.url.scheme, 'tcp');
  });

  test('publishes no self peer for an address nobody can dial', () {
    for (final host in [
      '0.0.0.0',
      '::',
      '127.0.0.1',
      '127.0.0.2',
      '::1',
      '::ffff:127.0.0.1',
      'localhost',
    ]) {
      final network = listenerNetwork(
        local: [Uri(scheme: 'tcp', host: host, port: 11010).toString()],
      );
      expect(selfPeersForShare(network), isEmpty, reason: host);
    }

    expect(selfPeersForShare(listenerNetwork()), isEmpty);
    expect(
      selfPeersForShare(
        listenerNetwork(local: ['tcp://user:pass@198.51.100.7:1']),
      ),
      isEmpty,
      reason: 'a listener credential is never shared',
    );
    expect(
      canOfferSelfPeer(
        listenerNetwork(local: ['tcp://0.0.0.0:0', 'tcp://198.51.100.7:0']),
      ),
      isFalse,
      reason: 'dynamic port 0 listeners cannot be dialed by peers',
    );
  });

  test('keeps the listener path a websocket peer needs', () {
    final peer = selfPeersForShare(
      listenerNetwork(local: ['wss://198.51.100.7:443/ws']),
    ).firstOrNull;

    expect(peer?.address, 'wss://198.51.100.7:443/ws');
    expect(peer?.url.path, '/ws');
    expect(peer?.url.scheme, 'wss');
  });

  test('keeps the first connection URL when listener paths differ', () {
    final peer = selfPeersForShare(
      listenerNetwork(
        mapped: [Uri.parse('wss://198.51.100.7:443/ws')],
        local: ['tcp://198.51.100.7:443'],
      ),
    ).firstOrNull;

    expect(peer?.url.scheme, 'wss');
    expect(peer?.url.path, '/ws');
  });

  test('shares a self peer the receiver reaches on the same path', () {
    final document = shareNetwork(
      listenerNetwork(local: ['wss://198.51.100.7:443/ws']),
      options: const ShareOptions(selfPeerMode: SelfPeerMode.append),
    );

    final imported = networkFromShare(
      ShareDocument.decode(document.encode()),
      takenNames: [],
    );

    expect(imported.nodes.last.url, Uri.parse('wss://198.51.100.7:443/ws'));
  });

  test('carries the public key secure mode generated', () {
    final key = base64.encode(List<int>.filled(32, 7));
    final network = listenerNetwork(local: [])
      ..listeners = ['tcp://198.51.100.7:11010']
      ..secureMode = SecureMode(enabled: true, localPublicKey: ' $key ');

    expect(selfPeersForShare(network).firstOrNull?.publicKey, key);
  });

  test('offers this device without a key it cannot publish', () {
    for (final secureMode in [
      null,
      SecureMode(
        enabled: false,
        localPublicKey: base64.encode(List.filled(32, 7)),
      ),
      SecureMode(enabled: true),
      SecureMode(
        enabled: true,
        localPublicKey: base64.encode(List.filled(16, 7)),
      ),
      SecureMode(enabled: true, localPublicKey: 'not a key!'),
    ]) {
      final network = listenerNetwork(local: [])
        ..listeners = ['tcp://198.51.100.7:11010']
        ..secureMode = secureMode;

      final peer = selfPeersForShare(network).firstOrNull;
      expect(peer?.address, 'tcp://198.51.100.7:11010');
      expect(peer?.publicKey, isNull, reason: '$secureMode');
    }
  });

  test('adds this device as an ordinary peer when asked', () {
    final network = listenerNetwork(local: ['tcp://198.51.100.7:11010']);

    final document = shareNetwork(
      network,
      options: const ShareOptions(selfPeerMode: SelfPeerMode.append),
    );

    expect(document.peers.map((peer) => peer.address), [
      'tcp://relay.example.com:11010',
      'tcp://198.51.100.7:11010',
    ]);
    // No marker field: the receiver imports it as one more peer.
    final peers =
        (jsonDecode(document.encode()) as Map<String, Object?>)['peers']
            as List<Object?>;
    expect((peers.last as Map<String, Object?>).keys, ['url']);
  });

  test('does not add a peer the network already lists', () {
    final network = listenerNetwork(local: ['tcp://relay.example.com:11010']);

    final document = shareNetwork(
      network,
      options: const ShareOptions(selfPeerMode: SelfPeerMode.append),
    );

    expect(document.peers.map((peer) => peer.address), [
      'tcp://relay.example.com:11010',
    ]);
  });

  test('caps total peers at shareMaxPeers when appending self peers', () {
    final network = listenerNetwork(local: ['tcp://198.51.100.7:11010']);
    network.nodes = [
      for (var index = 0; index < shareMaxPeers; index++)
        Node(
          url: Uri(scheme: 'tcp', host: 'relay$index.example.com', port: 11010),
          name: 'peer-$index',
        ),
    ];

    final document = shareNetwork(
      network,
      options: const ShareOptions(selfPeerMode: SelfPeerMode.append),
    );
    expect(document.peers, hasLength(shareMaxPeers));
  });

  test('a share with no options changes nothing on the wire', () {
    final network = sentinelNetwork();

    final chosen = shareNetwork(network, options: noShareOptions);

    expect(chosen.encode(), shareNetwork(network).encode());
    expect(chosen.configs, isNull);
  });

  test('shares no configs until the sender asks for them', () {
    final network = listenerNetwork(local: ['tcp://198.51.100.7:11010'])
      ..flags = (NetworkFlags()
        ..noTun = true
        ..dnsZone = 'home.example.com.');
    // The network does differ from the defaults, so only the option can keep
    // the key off the wire.
    expect(configsOf(network, includeTransport: true), isNotNull);

    final plain = shareNetwork(network);

    expect(plain.configs, isNull);
    expect(plain.toJson().containsKey('configs'), isFalse);
    expect(
      plain.encode(),
      shareNetwork(network, options: noShareOptions).encode(),
    );
  });

  test('shares no configs for a network that runs at the defaults', () {
    final plain = listenerNetwork();

    final document = shareNetwork(
      plain,
      options: const ShareOptions(
        includeDns: true,
        includeTransport: true,
        includeStun: true,
      ),
    );

    expect(document.configs, isNull);
    expect(document.encode(), shareNetwork(plain).encode());
  });

  test('shares the zone only when the network answers Magic DNS', () {
    final zoneOnly = listenerNetwork()
      ..flags = (NetworkFlags()..dnsZone = 'home.example.com.');
    expect(configsOf(zoneOnly), isNull, reason: 'Magic DNS is off');

    final noTun = listenerNetwork()
      ..flags = (NetworkFlags()
        ..noTun = true
        ..acceptDns = true
        ..dnsZone = 'home.example.com.');
    expect(configsOf(noTun)?.dnsZone, isNull, reason: 'no TUN answers none');
  });

  test('shares No TUN, and never Magic DNS beside it', () {
    final document = shareNetwork(
      listenerNetwork()
        ..flags = (NetworkFlags()
          ..noTun = true
          ..acceptDns = true),
      options: const ShareOptions(includeDns: true, includeTransport: true),
    );

    expect(document.configs?.noTun, isTrue);
    expect(document.configs?.acceptDns, isFalse);
    expect(document.configs?.dnsZone, isNull);
  });

  test('shares Magic DNS under the zone the network runs', () {
    final document = shareNetwork(
      listenerNetwork()
        ..flags = (NetworkFlags()
          ..acceptDns = true
          ..dnsZone = 'home.example.com.'),
      options: const ShareOptions(includeDns: true),
    );

    expect(document.configs?.noTun, isFalse);
    expect(document.configs?.acceptDns, isTrue);
    expect(document.configs?.dnsZone, 'home.example.com.');
  });

  test('imports the configs a share carried', () {
    final network = networkFromShare(
      ShareDocument(
        kind: ShareKind.network,
        name: 'alpha',
        configs: const SharedConfigs(noTun: true, dnsZone: 'home.example.com.'),
        peers: sharedNetworkDocument().peers,
      ),
      takenNames: [],
    );

    expect(network.flags.noTun, isTrue);
    expect(network.flags.acceptDns, isFalse);
    expect(network.flags.dnsZone, 'home.example.com.');
    expect(network.dns?.domain, 'home.example.com.');
  });

  test('imports a share without configs at the defaults', () {
    final network = networkFromShare(sharedNetworkDocument(), takenNames: []);

    final defaults = NetworkFlags();
    expect(network.flags.noTun, defaults.noTun);
    expect(network.flags.acceptDns, defaults.acceptDns);
    expect(network.flags.dnsZone, defaults.dnsZone);
    expect(network.dns, isNull);
  });

  test(
    'shares essential CIDR, encryption, secure, and private mode automatically',
    () {
      final sender = listenerNetwork()
        ..dhcp = false
        ..ipv4 = '10.144.144.1/24'
        ..dhcpv6 = false
        ..ipv6 = 'fd00:1234::1/64'
        ..secureMode = SecureMode(
          enabled: true,
          localPrivateKey: base64.encode(List<int>.filled(32, 3)),
        )
        ..flags = (NetworkFlags()
          ..enableIpv6 = true
          ..enableEncryption = true
          ..encryptionAlgorithm = EncryptionAlgorithm.chacha20
          ..privateMode = true);

      final doc = shareNetwork(sender);
      final decoded = ShareDocument.decode(doc.encode());
      final imported = networkFromShare(decoded, takenNames: []);

      expect(imported.dhcp, isTrue);
      expect(imported.dhcpIpv4Cidr, '10.144.144.0/24');
      expect(imported.ipv4, isNull);
      expect(imported.dhcpv6, isTrue);
      expect(imported.dhcpIpv6Cidr, 'fd00:1234::/64');
      expect(imported.ipv6, isNull);
      expect(imported.flags.encryptionAlgorithm, EncryptionAlgorithm.chacha20);
      expect(imported.flags.privateMode, isTrue);
      expect(imported.secureMode?.enabled, isTrue);
      expect(imported.secureMode?.localPrivateKey, isNull);
    },
  );

  test(
    'supports directOnly mode, peer filtering, and wildcard host synthesis',
    () {
      final network = Network()
        ..networkName = 'alpha'
        ..listeners = ['tcp://0.0.0.0:11010', 'udp://0.0.0.0:11010']
        ..nodes = [
          Node(url: Uri.parse('tcp://relay1.example.com:11010'), name: 'r1'),
          Node(url: Uri.parse('tcp://relay2.example.com:11010'), name: 'r2'),
        ];

      final filtered = shareNetwork(
        network,
        options: const ShareOptions(excludedPeerIndices: {0}),
      );
      expect(filtered.peers.map((p) => p.address), [
        'tcp://relay2.example.com:11010',
      ]);

      final direct = shareNetwork(
        network,
        options: const ShareOptions(
          selfPeerMode: SelfPeerMode.directOnly,
          selfHost: '192.168.1.50',
        ),
      );
      expect(direct.peers.map((p) => p.address), [
        'tcp://192.168.1.50:11010',
        'udp://192.168.1.50:11010',
      ]);
    },
  );

  test('shares optional transport and STUN configs when opted in', () {
    final network = listenerNetwork()
      ..stunServers = ['stun.example.com:3478']
      ..flags = (NetworkFlags()
        ..mtu = 1420
        ..defaultProtocol = NodeProtocol.quic
        ..compressionAlgorithm = CompressionAlgorithm.zstd
        ..latencyFirst = true);

    final doc = shareNetwork(
      network,
      options: const ShareOptions(includeTransport: true, includeStun: true),
    );
    expect(doc.configs?.hasTransport, isTrue);
    expect(doc.configs?.hasStun, isTrue);

    final imported = networkFromShare(
      ShareDocument.decode(doc.encode()),
      takenNames: [],
    );

    expect(imported.flags.mtu, 1420);
    expect(imported.flags.defaultProtocol, NodeProtocol.quic);
    expect(imported.flags.compressionAlgorithm, CompressionAlgorithm.zstd);
    expect(imported.flags.latencyFirst, isTrue);
    expect(imported.stunServers, ['stun.example.com:3478']);
  });

  test('rejects non-canonical IPv6 undialables and normalizes bracketed/uppercase hosts', () {
    final undialables = listenerNetwork(
      local: [
        'tcp://[::0]:11010',
        'tcp://[0::0]:11010',
        'tcp://[0:0:0:0:0:0:0:1]:11010',
        'tcp://[fe80::1]:11010',
        'tcp://169.254.1.1:11010',
        'tcp://[::ffff:0.0.0.0]:11010',
      ],
    );
    expect(dialableListenersOf(undialables), isEmpty);
    expect(
      wildcardListenersOf(
        Network()..listeners = ['tcp://[::0]:11010', 'tcp://[0::0]:11011'],
      ).map((u) => u.toString()),
      ['tcp://[::0]:11010', 'tcp://[0::0]:11011'],
    );

    final dualStack = Network()
      ..listeners = ['tcp://0.0.0.0:11010', 'tcp://[::]:11011'];
    expect(
      synthesizeListenersForHost(
        dualStack,
        '[2001:DB8::1]',
      ).map((u) => u.toString()),
      ['tcp://[2001:db8::1]:11011'],
    );
    expect(
      synthesizeListenersForHost(
        dualStack,
        'Home.Example.COM',
      ).map((u) => u.toString()),
      ['tcp://home.example.com:11010', 'tcp://home.example.com:11011'],
    );
  });

  test(
    'guest share strips networkSecret and forces self public key + secureMode',
    () {
      final selfPub = base64.encode(List<int>.filled(32, 9));
      final guestKey = base64.encode(List<int>.filled(32, 12));
      final sender = Network()
        ..networkName = 'alpha'
        ..networkSecret = 'top-secret'
        ..listeners = ['tcp://198.51.100.7:11010']
        ..secureMode = SecureMode(enabled: true, localPublicKey: selfPub);

      final doc = shareNetwork(
        sender,
        options: ShareOptions(
          selfPeerMode: SelfPeerMode.directOnly,
          includeSelfPublicKey: false,
          guestCredential: SharedGuestCredential(
            id: 'guest-1',
            privateKey: guestKey,
            expiryUnix: 1900000000,
          ),
        ),
      );

      expect(doc.secret, isNull);
      expect(doc.hasSecret, isFalse);
      expect(doc.isGuest, isTrue);
      expect(doc.configs?.secureMode, isTrue);
      expect(doc.peers.single.publicKey, selfPub);

      final imported = networkFromShare(doc, takenNames: const []);
      expect(imported.networkSecret, isNull);
      expect(imported.secureMode?.enabled, isTrue);
      expect(imported.secureMode?.localPrivateKey, guestKey);
      expect(imported.secureMode?.localPublicKey, isNull);
    },
  );
}

/// A network with one saved peer and the listeners a test gives it, so the
/// self peer is the only thing that varies.
Network listenerNetwork({
  List<Uri> mapped = const [],
  List<String> local = const [],
}) => Network()
  ..networkName = 'alpha'
  ..mappedListeners = [...mapped]
  ..listeners = [...local]
  ..nodes = [
    Node(
      url: Uri(scheme: 'tcp', host: 'relay.example.com', port: 11010),
      name: 'tcp://relay.example.com:11010',
    ),
  ];
