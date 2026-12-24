import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:yukari_core/diagnostics/validation_rules.dart';
import 'package:yukari_core/models/network.dart';
import 'package:yukari_core/models/node.dart';

import '../utils/crypto_utils.dart';
import 'share_document.dart';

/// How a network share includes the sender's own device as a peer.
enum SelfPeerMode { off, append, directOnly }

/// All unique, dialable, credential-free listener URLs on [network],
/// preferring mapped listeners first.
List<Uri> dialableListenersOf(Network network) {
  final seen = <Uri>{};
  final result = <Uri>[];
  for (final raw in [
    for (final mapped in network.mappedListeners) mapped.toString(),
    ...network.listeners,
  ]) {
    final listener = Uri.tryParse(raw);
    if (listener == null ||
        listener.userInfo.isNotEmpty ||
        !isValidNodeUrl(raw, listener) ||
        _undialable(listener.host) ||
        !shareableHost(listener.host)) {
      continue;
    }
    if (seen.add(listener)) result.add(listener);
  }
  return result;
}

/// All unique, credential-free wildcard listeners on [network] that can be
/// paired with a reachable host address.
List<Uri> wildcardListenersOf(Network network) {
  final seen = <Uri>{};
  final result = <Uri>[];
  for (final raw in network.listeners) {
    final parsed = parseListenerUri(raw);
    if (parsed == null ||
        parsed.uri.userInfo.isNotEmpty ||
        !_isWildcardHost(parsed.host) ||
        parsed.port == 0) {
      continue;
    }
    final probe = parsed.uri.replace(host: '127.0.0.1');
    if (!isValidNodeUrl(probe.toString(), probe)) continue;
    if (seen.add(parsed.uri)) result.add(parsed.uri);
  }
  return result;
}

/// Whether [network] has any dialable or wildcard listener to offer itself.
bool canOfferSelfPeer(Network network) =>
    dialableListenersOf(network).isNotEmpty ||
    wildcardListenersOf(network).isNotEmpty;

/// Whether [network] has any listener template compatible with an IPv6 host.
bool canSynthesizeIpv6Host(Network network) {
  final wildcards = wildcardListenersOf(network);
  final templates = wildcards.isNotEmpty
      ? wildcards
      : dialableListenersOf(network);
  return templates.any((t) {
    final addr = InternetAddress.tryParse(_stripBrackets(t.host));
    return addr?.type != InternetAddressType.IPv4;
  });
}

/// Builds dialable peer URLs for [host] from [network]'s wildcard listeners
/// (falling back to dialable listeners when no wildcard listener exists).
List<Uri> synthesizeListenersForHost(Network network, String host) {
  final normalized = _normalizeHostInput(host);
  if (normalized == null ||
      _undialable(normalized) ||
      !shareableHost(normalized)) {
    return const [];
  }
  final hostAddr = InternetAddress.tryParse(normalized);
  final isIpv4 = hostAddr?.type == InternetAddressType.IPv4;
  final isIpv6 = hostAddr?.type == InternetAddressType.IPv6;
  final wildcards = wildcardListenersOf(network);
  final templates = wildcards.isNotEmpty
      ? wildcards
      : dialableListenersOf(network);
  final seen = <Uri>{};
  final result = <Uri>[];
  for (final template in templates) {
    final templateAddr = InternetAddress.tryParse(
      _stripBrackets(template.host),
    );
    if (isIpv6 && templateAddr?.type == InternetAddressType.IPv4) continue;
    if (isIpv4 && templateAddr?.type == InternetAddressType.IPv6) continue;
    final candidate = Uri(
      scheme: template.scheme,
      host: (hostAddr?.address ?? normalized).toLowerCase(),
      port: template.hasPort ? template.port : null,
      path: template.path.isEmpty ? null : template.path,
      query: template.hasQuery ? template.query : null,
    );
    if (!isValidNodeUrl(candidate.toString(), candidate)) continue;
    if (seen.add(candidate)) result.add(candidate);
  }
  return result;
}

/// The public key already stored on [network] for secure mode, if valid.
String? syncPublicKeyOf(Network network) {
  final mode = network.secureMode;
  if (mode == null || !mode.enabled) return null;
  return _validBase64Key(mode.localPublicKey);
}

/// Whether [network] has a public key or a private key it can derive one from.
bool hasUsablePublicKeySource(Network network) {
  final mode = network.secureMode;
  if (mode == null || !mode.enabled) return false;
  return _validBase64Key(mode.localPublicKey) != null ||
      _validBase64Key(mode.localPrivateKey) != null;
}

/// Resolves [network]'s secure-mode public key, deriving it from
/// `localPrivateKey` if `localPublicKey` is absent.
Future<String?> resolvePublicKeyOf(Network network) async {
  if (syncPublicKeyOf(network) case final key?) return key;
  final mode = network.secureMode;
  if (mode == null || !mode.enabled) return null;
  final privateKey = _validBase64Key(mode.localPrivateKey);
  if (privateKey == null) return null;
  try {
    return await derivePublicKey(privateKey);
  } on ArgumentError {
    return null;
  }
}

/// Builds the [SharedPeer] entries for this device on [network].
List<SharedPeer> selfPeersForShare(
  Network network, {
  String? customHost,
  bool includePublicKey = true,
  String? resolvedPublicKey,
  Set<Uri> existingPeerUrls = const {},
}) {
  final trimmedHost = customHost?.trim() ?? '';
  final urls = trimmedHost.isNotEmpty
      ? synthesizeListenersForHost(network, trimmedHost)
      : dialableListenersOf(network);
  if (urls.isEmpty) return const [];
  final publicKey = includePublicKey
      ? (resolvedPublicKey ?? syncPublicKeyOf(network))
      : null;
  return [
    for (final url in urls)
      if (!existingPeerUrls.contains(url))
        SharedPeer(url: url, publicKey: publicKey),
  ];
}

String? _normalizeHostInput(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
    final inner = trimmed.substring(1, trimmed.length - 1);
    return InternetAddress.tryParse(inner)?.type == InternetAddressType.IPv6
        ? inner
        : null;
  }
  return trimmed;
}

String _stripBrackets(String host) => host.startsWith('[') && host.endsWith(']')
    ? host.substring(1, host.length - 1)
    : host;

bool _isZeroAddress(InternetAddress address) =>
    address.rawAddress.every((b) => b == 0);

InternetAddress? _embeddedIpv4(InternetAddress address) {
  if (address.type != InternetAddressType.IPv6) return null;
  final bytes = address.rawAddress;
  for (var i = 0; i < 10; i++) {
    if (bytes[i] != 0) return null;
  }
  if (bytes[10] != 0xff || bytes[11] != 0xff) return null;
  return InternetAddress.fromRawAddress(Uint8List.sublistView(bytes, 12, 16));
}

bool _isWildcardHost(String host) {
  final clean = _stripBrackets(host.trim());
  if (clean.isEmpty) return true;
  final addr = InternetAddress.tryParse(clean);
  if (addr == null) return false;
  if (_isZeroAddress(addr)) return true;
  if (_embeddedIpv4(addr) case final ipv4?) return _isZeroAddress(ipv4);
  return false;
}

bool _isUndialableAddress(InternetAddress addr) {
  if (_isZeroAddress(addr) ||
      addr.isLoopback ||
      addr.isLinkLocal ||
      addr.isMulticast) {
    return true;
  }
  if (_embeddedIpv4(addr) case final ipv4?) {
    return _isUndialableAddress(ipv4);
  }
  return false;
}

bool _undialable(String host) {
  final clean = _stripBrackets(host.trim());
  if (clean.isEmpty) return true;
  if (clean.toLowerCase() == 'localhost') return true;
  final addr = InternetAddress.tryParse(clean);
  return addr != null && _isUndialableAddress(addr);
}

String? _validBase64Key(String? raw) {
  final key = raw?.trim();
  if (key == null || key.isEmpty) return null;
  try {
    return base64.decode(key).length == 32 ? key : null;
  } on FormatException {
    return null;
  }
}
