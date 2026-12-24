import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yukari/share/share_configs.dart';
import 'package:yukari/share/share_document.dart';

import 'share_fixture.dart';

void main() {
  test('round-trips a network document', () {
    final decoded = ShareDocument.decode(sharedNetworkDocument().encode());

    expect(decoded.kind, ShareKind.network);
    expect(decoded.name, 'alpha');
    expect(decoded.secret, 's3cret');
    expect(decoded.hasSecret, isTrue);
    expect(decoded.peers.map((peer) => peer.address), [
      'tcp://relay.example.com:11010',
      'wss://[::1]:443',
    ]);
    expect(decoded.peers.first.url.scheme, 'tcp');
    expect(decoded.peers.first.publicKey, 'public-key');
    expect(decoded.peers.last.publicKey, isNull);
  });

  test('round-trips an unnamed node document', () {
    final decoded = ShareDocument.decode(sharedNodeDocument().encode());

    expect(decoded.kind, ShareKind.node);
    expect(decoded.name, isNull);
    expect(decoded.secret, isNull);
    expect(decoded.hasSecret, isFalse);
    expect(decoded.peers.single.address, 'quic://relay.example.com:11010');
    expect(decoded.peers.single.url.scheme, 'quic');
    expect(decoded.peers.single.publicKey, 'public-key');
    expect(decoded.peers.single.url.path, isEmpty);
  });

  test('round-trips a node document under its name', () {
    final decoded = ShareDocument.decode(
      sharedNodeDocument(name: ' Relay One ').encode(),
    );

    expect(decoded.kind, ShareKind.node);
    expect(decoded.name, 'Relay One');
    expect(decoded.peers.single.address, 'quic://relay.example.com:11010');
    expect(decoded.peers.single.url.scheme, 'quic');
  });

  test('carries the name only when the node has one', () {
    expect(sharedNodeDocument(name: 'Relay One').toJson()['name'], 'Relay One');
    expect(sharedNodeDocument().toJson().containsKey('name'), isFalse);
  });

  test('drops a blank node name', () {
    final decoded = ShareDocument.decodeRoot({
      ...sharedNodeDocument().toJson(),
      'name': '   ',
    });

    expect(decoded.name, isNull);
  });

  test('round-trips the configs a network carries', () {
    final document = ShareDocument(
      kind: ShareKind.network,
      name: 'alpha',
      configs: const SharedConfigs(
        noTun: true,
        acceptDns: false,
        dnsZone: 'home.example.com.',
      ),
      peers: sharedNetworkDocument().peers,
    );

    final decoded = ShareDocument.decode(document.encode());

    expect(decoded.configs?.noTun, isTrue);
    expect(decoded.configs?.acceptDns, isFalse);
    expect(decoded.configs?.dnsZone, 'home.example.com.');
  });

  test('decodes an old share without configs as config-less', () {
    expect(sharedNetworkDocument().configs, isNull);
    expect(
      ShareDocument.decode(sharedNetworkDocument().encode()).configs,
      isNull,
    );
    expect(sharedNetworkDocument().toJson().containsKey('configs'), isFalse);
  });

  test('round-trips an authority-relative peer path', () {
    final document = ShareDocument(
      kind: ShareKind.node,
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
    );

    final peersJson =
        (jsonDecode(document.encode()) as Map<String, Object?>)['peers']
            as List<Object?>;
    expect(
      (peersJson.single as Map<String, Object?>)['url'],
      'wss://relay.example.com:443/ws',
    );
    expect(
      ShareDocument.decode(document.encode()).peers.single.url.path,
      '/ws',
    );
  });

  test('accepts a percent-encoded path that round-trips', () {
    final decoded = ShareDocument.decode(
      jsonEncode({
        'v': 1,
        'kind': 'node',
        'peers': [
          {
            'host': 'relay.example.com',
            'port': 443,
            'protocols': ['wss'],
            'path': '/%E4%BD%A0%E5%A5%BD',
          },
        ],
      }),
    );

    expect(decoded.peers.single.url.path, '/%E4%BD%A0%E5%A5%BD');
  });

  test('encodes the versioned wire format', () {
    final json =
        jsonDecode(sharedNetworkDocument().encode()) as Map<String, Object?>;

    expect(json['v'], shareDocumentVersion);
    expect(json['kind'], 'network');
    expect(json['name'], 'alpha');
    expect(json['secret'], 's3cret');
    expect(json['peers'], [
      {'url': 'tcp://relay.example.com:11010', 'publicKey': 'public-key'},
      {'url': 'wss://[::1]:443'},
    ]);
  });

  test('decodes a parsed root, so a bundle can reuse the field checks', () {
    final root =
        jsonDecode(sharedNodeDocument().encode()) as Map<String, Object?>;

    final decoded = ShareDocument.decodeRoot(root);

    expect(decoded.kind, ShareKind.node);
    expect(decoded.peers.single.address, 'quic://relay.example.com:11010');
    expect(
      () => ShareDocument.decodeRoot({...root, 'kind': 'bundle'}),
      throwsFormatException,
    );
  });

  test('trims a name, drops a blank secret and deduplicates protocols', () {
    final decoded = ShareDocument.decode(
      jsonEncode({
        'v': 1,
        'kind': 'network',
        'name': ' alpha ',
        'secret': '   ',
        'peers': [
          {
            'host': 'relay.example.com',
            'port': 11010,
            'protocols': ['tcp', 'tcp', 'udp'],
          },
        ],
      }),
    );

    expect(decoded.name, 'alpha');
    expect(decoded.hasSecret, isFalse);
    expect(decoded.peers.map((peer) => peer.url.scheme), ['tcp', 'udp']);
  });

  test('full URLs keep schemes, subpaths and query parameters', () {
    final peer = SharedPeer(
      url: Uri.parse('http://localhost:11451/ws?route=one'),
      publicKey: 'pin',
    );
    final document = ShareDocument(kind: ShareKind.node, peers: [peer]);
    final decoded = ShareDocument.decode(document.encode()).peers.single;
    expect(decoded.url, peer.url);
    expect(decoded.publicKey, 'pin');
    for (final url in [
      '',
      'localhost:11451/ws',
      'tcp://localhost',
      'tcp://localhost:70000',
      'ws://localhost:0/ws',
      'ws://localhost/ws#fragment',
      'ws://user:pass@localhost/ws',
    ]) {
      expect(
        () => ShareDocument.decodeRoot({
          'v': shareDocumentVersion,
          'kind': 'node',
          'peers': [
            {'url': url},
          ],
        }),
        throwsFormatException,
        reason: url,
      );
    }
  });

  test('refuses malformed documents instead of accepting half of one', () {
    final base = sharedNetworkDocument().toJson();
    final peer = {
      'host': 'relay.example.com',
      'port': 11010,
      'protocols': ['tcp'],
    };
    final node = sharedNodeDocument().toJson();
    String network(Map<String, Object?> changes) =>
        jsonEncode({...base, ...changes});
    String peerWith(Map<String, Object?> changes) => network({
      'v': 1,
      'peers': [
        {...peer, ...changes},
      ],
    });
    final noVersion = Map.of(base)..remove('v');
    final noName = Map.of(base)..remove('name');

    final invalid = <String, String>{
      'not JSON': 'nope',
      'not an object': '[]',
      'no version': jsonEncode(noVersion),
      'newer version': network({'v': shareDocumentVersion + 1}),
      'unknown kind': network({'kind': 'device'}),
      'network without a name': jsonEncode(noName),
      'network with a blank name': network({'name': '   '}),
      'name longer than 128 characters': network({'name': 'a' * 129}),
      'node share with a name longer than 128 characters': jsonEncode({
        ...node,
        'name': 'a' * 129,
      }),
      'node share with a non-text name': jsonEncode({...node, 'name': 42}),
      'node share with a secret': jsonEncode({...node, 'secret': 'secret'}),
      'node share with configs': jsonEncode({
        ...node,
        'configs': {'noTun': true},
      }),
      'configs that are not an object': network({'configs': 'noTun'}),
      'configs with a non-boolean flag': network({
        'configs': {'noTun': 'yes'},
      }),
      'configs without a TUN and with DNS': network({
        'configs': {'noTun': true, 'acceptDns': true},
      }),
      'configs with an untrimmed zone': network({
        'configs': {'dnsZone': ' et.net.'},
      }),
      'configs with an empty zone': network({
        'configs': {'dnsZone': ''},
      }),
      'configs with a relative zone': network({
        'configs': {'dnsZone': 'home..example.com'},
      }),
      'configs with an over-long zone': network({
        'configs': {'dnsZone': 'a' * 254},
      }),
      'configs with a non-text zone': network({
        'configs': {'dnsZone': 42},
      }),
      'configs with an underscore zone': network({
        'configs': {'dnsZone': '_foo.example.com'},
      }),
      'node share with two peers': jsonEncode({
        ...node,
        'peers': [
          peer,
          {...peer, 'port': 443},
        ],
      }),
      'no peers': network({'peers': <Object?>[]}),
      'more than shareMaxPeers peers': network({
        'peers': List<Object?>.filled(shareMaxPeers + 1, peer),
      }),
      'peer is not an object': network({
        'peers': ['nope'],
      }),
      'peer without a host': peerWith({'host': null}),
      'peer with a blank host': peerWith({'host': '   '}),
      'host longer than 253 characters': peerWith({'host': 'a' * 254}),
      'host with whitespace': peerWith({'host': 'relay example.com'}),
      'host with a path': peerWith({'host': 'relay/example.com'}),
      'host with user info': peerWith({'host': 'user@relay.example.com'}),
      'host with a query': peerWith({'host': 'relay.example.com?x=1'}),
      'host with a fragment': peerWith({'host': 'relay.example.com#x'}),
      'host that is a host and port': peerWith({'host': 'evil.com:80'}),
      'host with a percent escape': peerWith({'host': 'a%41b'}),
      'host with an encoded slash': peerWith({'host': 'a%2Fb'}),
      'host that does not round-trip': peerWith({'host': '例子.com'}),
      'path without a leading slash': peerWith({'path': 'ws'}),
      'path longer than 256 characters': peerWith({'path': '/${'a' * 256}'}),
      'path with a query': peerWith({'path': '/ws?x=1'}),
      'path with a fragment': peerWith({'path': '/ws#x'}),
      'path with whitespace': peerWith({'path': '/w s'}),
      'path that does not round-trip': peerWith({'path': '/你好'}),
      'peer without a port': peerWith({'port': null}),
      'peer with port 0': peerWith({'port': 0}),
      'peer with port 65536': peerWith({'port': 65536}),
      'peer with a text port': peerWith({'port': '11010'}),
      'peer without protocols': peerWith({'protocols': <Object?>[]}),
      'peer with an unknown protocol': peerWith({
        'protocols': ['ftp'],
      }),
      'peer with a non-text protocol': peerWith({
        'protocols': [42],
      }),
      'public key longer than 512 characters': peerWith({
        'publicKey': 'k' * 513,
      }),
      'secret longer than 512 characters': network({'secret': 's' * 513}),
      'content larger than shareMaxBytes': jsonEncode({
        ...base,
        'padding': 'x' * (shareMaxBytes + 1),
      }),
      'configs with hex IPv4 prefix': network({
        'configs': {'dhcpIpv4Cidr': '10.0.0.0/0x18'},
      }),
      'configs with signed IPv6 prefix': network({
        'configs': {'dhcpIpv6Cidr': 'fd00::/+64'},
      }),
      'configs with trailing-colon STUN': network({
        'configs': {
          'stunServers': ['stun.example.com:'],
        },
      }),
    };

    invalid.forEach((description, content) {
      expect(
        () => ShareDocument.decode(content),
        throwsFormatException,
        reason: description,
      );
    });
  });

  test(
    'accepts mixed-case hosts, uppercase IPv6 hex, and uppercase DNS zones',
    () {
      expect(shareableHost('MyServer.Example.COM'), isTrue);
      expect(shareableHost('2001:DB8::1'), isTrue);

      final encoded = jsonEncode({
        'v': shareDocumentVersion,
        'kind': 'network',
        'name': 'alpha',
        'configs': {'acceptDns': true, 'dnsZone': 'MyHome.lan.'},
        'peers': [
          {'url': 'tcp://MyServer.Example.COM:11010'},
          {'url': 'tcp://[2001:DB8::1]:11010'},
        ],
      });
      final decoded = ShareDocument.decode(encoded);
      expect(decoded.configs?.dnsZone, 'MyHome.lan.');
      expect(decoded.peers.first.url.host, 'myserver.example.com');
      expect(decoded.peers.last.url.host, '2001:db8::1');
    },
  );

  test('round-trips a v4 guest share document without a network secret', () {
    final privateKey = base64.encode(List<int>.generate(32, (i) => i + 1));
    final doc = ShareDocument(
      kind: ShareKind.network,
      name: 'guest-net',
      configs: const SharedConfigs(secureMode: true),
      guest: SharedGuestCredential(
        id: 'guest-1',
        privateKey: privateKey,
        expiryUnix: 1900000000,
      ),
      peers: sharedNetworkDocument().peers,
    );

    final encoded = doc.encode();
    final raw = jsonDecode(encoded) as Map<String, Object?>;
    expect(raw['v'], 4);
    expect(raw.containsKey('secret'), isFalse);

    final decoded = ShareDocument.decode(encoded);
    expect(decoded.isGuest, isTrue);
    expect(decoded.secret, isNull);
    expect(decoded.guest?.id, 'guest-1');
    expect(decoded.guest?.privateKey, privateKey);
    expect(decoded.guest?.expiryUnix, 1900000000);
    expect(decoded.configs?.secureMode, isTrue);
  });

  test('remains backward compatible with v1, v2, and v3 documents', () {
    for (final v in [2, 3]) {
      final decoded = ShareDocument.decode(
        jsonEncode({
          'v': v,
          'kind': 'network',
          'name': 'legacy-$v',
          'secret': 'pw',
          'peers': [
            {'url': 'tcp://relay.example.com:11010'},
          ],
        }),
      );
      expect(decoded.name, 'legacy-$v');
      expect(decoded.secret, 'pw');
      expect(decoded.guest, isNull);
    }
  });

  test(
    'rejects malformed guest credentials and guest + secret combinations',
    () {
      final validKey = base64.encode(List<int>.filled(32, 7));
      final validGuest = {
        'id': 'guest-1',
        'privateKey': validKey,
        'expiryUnix': 1900000000,
      };
      final invalidCases = <String, Map<String, Object?>>{
        'guest not object': {
          'v': 4,
          'kind': 'network',
          'name': 'n',
          'guest': 'bad',
          'peers': [
            {'url': 'tcp://relay.example.com:11010'},
          ],
        },
        'blank guest id': {
          'v': 4,
          'kind': 'network',
          'name': 'n',
          'guest': {...validGuest, 'id': '   '},
          'peers': [
            {'url': 'tcp://relay.example.com:11010'},
          ],
        },
        'overlong guest id': {
          'v': 4,
          'kind': 'network',
          'name': 'n',
          'guest': {...validGuest, 'id': 'a' * 129},
          'peers': [
            {'url': 'tcp://relay.example.com:11010'},
          ],
        },
        'invalid base64 key': {
          'v': 4,
          'kind': 'network',
          'name': 'n',
          'guest': {...validGuest, 'privateKey': 'not-base64!!!'},
          'peers': [
            {'url': 'tcp://relay.example.com:11010'},
          ],
        },
        'short private key': {
          'v': 4,
          'kind': 'network',
          'name': 'n',
          'guest': {
            ...validGuest,
            'privateKey': base64.encode(List<int>.filled(31, 1)),
          },
          'peers': [
            {'url': 'tcp://relay.example.com:11010'},
          ],
        },
        'negative expiryUnix': {
          'v': 4,
          'kind': 'network',
          'name': 'n',
          'guest': {...validGuest, 'expiryUnix': -1},
          'peers': [
            {'url': 'tcp://relay.example.com:11010'},
          ],
        },
        'missing expiryUnix': {
          'v': 4,
          'kind': 'network',
          'name': 'n',
          'guest': {'id': 'g1', 'privateKey': validKey},
          'peers': [
            {'url': 'tcp://relay.example.com:11010'},
          ],
        },
        'guest on node share': {
          'v': 4,
          'kind': 'node',
          'guest': validGuest,
          'peers': [
            {'url': 'tcp://relay.example.com:11010'},
          ],
        },
        'guest with network secret': {
          'v': 4,
          'kind': 'network',
          'name': 'n',
          'secret': 'leaked',
          'guest': validGuest,
          'peers': [
            {'url': 'tcp://relay.example.com:11010'},
          ],
        },
      };

      invalidCases.forEach((reason, json) {
        expect(
          () => ShareDocument.decodeRoot(json),
          throwsFormatException,
          reason: reason,
        );
      });

      final illegalDoc = ShareDocument(
        kind: ShareKind.network,
        name: 'n',
        secret: 'leaked',
        guest: SharedGuestCredential(
          id: 'g1',
          privateKey: validKey,
          expiryUnix: 0,
        ),
        peers: sharedNetworkDocument().peers,
      );
      expect(() => illegalDoc.encode(), throwsStateError);
    },
  );
}
