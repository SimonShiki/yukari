import 'dart:convert';

import 'package:yukari_core/models/node.dart';

import 'share_configs.dart';

part 'share_document_v1.dart';

/// The share format version [ShareDocument.encode] writes; a document from a
/// newer version is refused rather than guessed at.
const int shareDocumentVersion = 4;

/// Whether [version] is a supported wire format version (v1 through v4).
bool isSupportedShareVersion(Object? version) =>
    version is int && version >= 1 && version <= shareDocumentVersion;

/// The media type a share document carries when it leaves the app.
const String shareContentType = 'application/vnd.yukari.share+json';

/// The largest document content [ShareDocument.decode] accepts, in bytes.
const int shareMaxBytes = 64 * 1024;

/// The most peers a share document may carry.
const int shareMaxPeers = 64;

/// The longest name a share document may carry.
///
/// A sender clamps a name to this before encoding, so the number has to match
/// the limit the validator enforces.
const int shareMaxNameLength = 128;

/// The longest credential id a guest share document may carry.
const int shareMaxCredentialIdLength = 128;
const int _maxHostLength = 253;
const int _maxKeyLength = 512; // The longest secret or public key.

final RegExp _invalidHostCharacters = RegExp(r'[\s/@?#%]');

/// Whether a shared document describes a whole network or a single node.
enum ShareKind { network, node }

/// One peer of a shared network, or the single peer of a shared node.
final class SharedPeer {
  const SharedPeer({required this.url, this.publicKey});

  final Uri url;
  final String? publicKey;

  String get address => url.toString();

  Map<String, Object?> toJson() => {
    'url': url.toString(),
    if (publicKey != null) 'publicKey': publicKey,
  };
}

/// Temporary guest credential carried by a v4 guest-mode network share.
final class SharedGuestCredential {
  const SharedGuestCredential({
    required this.id,
    required this.privateKey,
    required this.expiryUnix,
  });

  final String id;
  final String privateKey;
  final int expiryUnix;

  Map<String, Object?> toJson() => {
    'id': id,
    'privateKey': privateKey,
    'expiryUnix': expiryUnix,
  };
}

/// The shareable subset of a saved network or node.
///
/// A document carries only what the receiver needs: a network's name, its
/// secret, its peers and, when the sender chose to include them, its
/// non-essential config, or a single node and its name. [encode] writes the
/// compact, versioned JSON a QR payload or the clipboard carries; a channel
/// may compress it, and [decode] reads the JSON back.
///
/// Version 2 carries full peer URLs. Version 1 peers are accepted on import
/// and expanded into one URL per protocol.
final class ShareDocument {
  const ShareDocument({
    required this.kind,
    required this.peers,
    this.name,
    this.secret,
    this.configs,
    this.guest,
  });

  final ShareKind kind;

  /// A network's name, or the bookmark name of the shared node; absent when
  /// that node has no name.
  final String? name;

  /// The network's secret; absent from a node share, or when it has none.
  final String? secret;

  /// The network's non-essential config, when the sender shared it; absent
  /// from a node share, and from a network that runs at the import defaults.
  final SharedConfigs? configs;

  /// Temporary guest credential when shared in guest mode; mutually exclusive
  /// with [secret].
  final SharedGuestCredential? guest;

  final List<SharedPeer> peers;

  bool get hasSecret => secret != null;

  bool get isGuest => guest != null;

  /// The document as the compact JSON a share channel carries.
  String encode() => jsonEncode(toJson());

  Map<String, Object?> toJson() {
    if (guest != null && secret != null) {
      throw StateError('Guest share cannot carry a network secret');
    }
    return {
      'v': shareDocumentVersion,
      'kind': kind.name,
      if (name != null) 'name': name,
      if (secret != null) 'secret': secret,
      if (configs != null) 'configs': configs!.toJson(),
      if (guest != null) 'guest': guest!.toJson(),
      'peers': [for (final peer in peers) peer.toJson()],
    };
  }

  /// Parses untrusted [content], rejecting anything malformed.
  static ShareDocument decode(String content) => decodeRoot(parseRoot(content));

  /// The JSON object [content] holds, checked for the share size cap and shape.
  ///
  /// A payload arrives from a QR code of unknown origin, so the size cap and
  /// the object shape are checked before any field is read; a bundle and a
  /// single document share this step.
  static Map<String, Object?> parseRoot(String content) {
    if (utf8.encode(content).length > shareMaxBytes) {
      _reject('Share document is larger than $shareMaxBytes bytes');
    }

    final Object? root;
    try {
      root = jsonDecode(content);
    } on FormatException catch (error) {
      _reject('Not valid JSON: ${error.message}');
    }
    if (root is! Map<String, Object?>) {
      _reject('Expected a share document object');
    }
    return root;
  }

  /// The document the decoded JSON [root] describes.
  ///
  /// A document arrives from a QR code of unknown origin, so every field is
  /// checked and a bad one throws a [FormatException] instead of being half
  /// accepted.
  static ShareDocument decodeRoot(Map<String, Object?> root) {
    final version = root['v'];
    if (!isSupportedShareVersion(version)) {
      _reject('Unsupported share format version: $version');
    }
    final kind = switch (root['kind']) {
      'network' => ShareKind.network,
      'node' => ShareKind.node,
      final Object? other => _reject('Unknown share kind: $other'),
    };
    final name = _sharedText(root['name'], 'name', shareMaxNameLength);
    final secret = _sharedText(root['secret'], 'secret', _maxKeyLength);
    final configs = configsFromJson(root['configs']);
    final guest = _guestFromJson(root['guest']);
    final peers = _sharedPeers(root['peers'], legacy: root['v'] == 1);

    if (kind == ShareKind.network) {
      if (name == null) _reject('A network share has no name');
      if (guest != null && secret != null) {
        _reject('A guest share cannot carry a network secret');
      }
    } else {
      if (secret != null) _reject('A node share carries no secret');
      if (configs != null) _reject('A node share carries no configs');
      if (guest != null) _reject('A node share carries no guest credential');
      if ((root['peers'] as List).length != 1) {
        _reject('A node share has exactly one peer');
      }
    }
    return ShareDocument(
      kind: kind,
      name: name,
      secret: secret,
      configs: configs,
      guest: guest,
      peers: peers,
    );
  }
}

SharedGuestCredential? _guestFromJson(Object? value) {
  if (value == null) return null;
  if (value is! Map<String, Object?>) {
    _reject('Share guest credential is not an object');
  }
  final id = _sharedText(value['id'], 'guest.id', shareMaxCredentialIdLength);
  if (id == null) _reject('Share guest.id is missing');
  final privateKey = _sharedText(
    value['privateKey'],
    'guest.privateKey',
    _maxKeyLength,
  );
  if (privateKey == null) _reject('Share guest.privateKey is missing');
  final List<int> decodedKey;
  try {
    decodedKey = base64.decode(privateKey);
  } on FormatException {
    _reject('Share guest.privateKey is not valid base64');
  }
  if (decodedKey.length != 32) {
    _reject('Share guest.privateKey must be 32 bytes');
  }
  final expiryUnix = value['expiryUnix'];
  if (expiryUnix is! int || expiryUnix < 0) {
    _reject('Share guest.expiryUnix must be a non-negative integer');
  }
  return SharedGuestCredential(
    id: id,
    privateKey: privateKey,
    expiryUnix: expiryUnix,
  );
}

Never _reject(String message) => throw FormatException(message);

/// A trimmed, non-blank string field, or null when it is absent or blank.
String? _sharedText(Object? value, String field, int maxLength) {
  if (value == null) return null;
  if (value is! String) _reject('Share $field is not a string');
  final text = value.trim();
  if (text.length > maxLength) {
    _reject('Share $field is longer than $maxLength characters');
  }
  return text.isEmpty ? null : text;
}

List<SharedPeer> _sharedPeers(Object? value, {required bool legacy}) {
  if (value is! List<Object?>) _reject('Share document has no peer list');
  if (value.isEmpty || value.length > shareMaxPeers) {
    _reject('Share document has an invalid peer count');
  }
  return [
    for (final (index, entry) in value.indexed)
      ...legacy
          ? _legacyPeer(entry, 'Peer ${index + 1}')
          : [_sharedPeer(entry, 'Peer ${index + 1}')],
  ];
}

/// Whether [host] can be a shared peer's host.
///
/// A sender checks the address it is about to publish with this, and the
/// receiver rejects anything that fails it, so both sides agree on one rule.
bool shareableHost(String host) {
  if (host.trim().isEmpty) return false;
  if (host.length > _maxHostLength) return false;
  if (_invalidHostCharacters.hasMatch(host)) return false;
  // The address has to round-trip (case-insensitively, matching EasyTier),
  // or import would reach a different peer.
  try {
    return Uri(host: host).host.toLowerCase() == host.toLowerCase();
  } on FormatException {
    return false;
  }
}

SharedPeer _sharedPeer(Object? entry, String field) {
  if (entry is! Map<String, Object?>) _reject('$field is not an object');
  final value = entry['url'];
  final url = value is String && value.length <= 4096
      ? Uri.tryParse(value)
      : null;
  if (url == null ||
      !isValidNodeUrl(value as String, url) ||
      !shareableHost(url.host) ||
      url.userInfo.isNotEmpty) {
    _reject('$field has an invalid connection URL');
  }
  return SharedPeer(
    url: url,
    publicKey: _sharedText(entry['publicKey'], 'publicKey', _maxKeyLength),
  );
}
