import 'dart:convert';

import 'package:test/test.dart';
import 'package:yukari_core/models/peer.dart';

void main() {
  Map<String, Object?> peerJson(List<Map<String, Object?>> conns) => {
    'route': {
      'peer_id': 42,
      'hostname': 'guest-a',
      'next_hop_peer_id': 42,
    },
    'peer': {'conns': conns},
  };

  final keyBytes = List<int>.generate(32, (i) => i);
  final standardKey = base64.encode(keyBytes);

  test('parses standard base64 noise_remote_static_pubkey', () {
    final peer = Peer.fromJson(
      peerJson([
        {'noise_remote_static_pubkey': standardKey},
      ]),
    );
    expect(peer.remotePublicKey, standardKey);
  });

  test('normalizes unpadded and URL-safe base64 public keys', () {
    final urlUnpadded = base64Url.encode(keyBytes).replaceAll('=', '');
    final peer = Peer.fromJson(
      peerJson([
        {'noise_remote_static_pubkey': '  $urlUnpadded  '},
      ]),
    );
    expect(peer.remotePublicKey, standardKey);
  });

  test('parses 32-byte array public key to standard base64', () {
    final peer = Peer.fromJson(
      peerJson([
        {'noise_remote_static_pubkey': keyBytes},
      ]),
    );
    expect(peer.remotePublicKey, standardKey);
  });

  test('falls back to a later connection when earlier lacks valid key', () {
    final peer = Peer.fromJson(
      peerJson([
        {'noise_remote_static_pubkey': 'invalid'},
        {'tunnel': {'tunnel_type': 'tcp'}},
        {'noise_remote_static_pubkey': keyBytes},
      ]),
    );
    expect(peer.remotePublicKey, standardKey);
  });

  test('returns null for missing, empty, wrong-length, or invalid keys', () {
    final invalidValues = <Object?>[
      null,
      '',
      '   ',
      'not-valid-base64!!!',
      base64.encode(List<int>.filled(31, 1)),
      base64.encode(List<int>.filled(33, 1)),
      List<int>.filled(31, 1),
      List<int>.filled(33, 1),
      [...List<int>.filled(31, 1), 256],
      [...List<int>.filled(31, 1), -1],
      [...List<int>.filled(31, 1), 'x'],
      12345,
      {'key': standardKey},
    ];

    for (final value in invalidValues) {
      final peer = Peer.fromJson(
        peerJson([
          {'noise_remote_static_pubkey': value},
        ]),
      );
      expect(peer.remotePublicKey, isNull, reason: 'value=$value');
    }
  });
}
