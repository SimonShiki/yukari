import 'dart:convert';
import 'dart:io';

import 'package:yukari_core/diagnostics/validation_rules.dart';
import 'package:yukari_core/models/network.dart';
import 'package:yukari_core/models/node.dart';

import '../utils/crypto_utils.dart';
import 'share_document.dart';

/// How a network share includes the sender's own device as a peer.
enum SelfPeerMode { off, append, directOnly }

const Set<String> _wildcardHosts = {'', '0.0.0.0', '::', '0:0:0:0:0:0:0:0'};

const Set<String> _undialableHosts = {
  ..._wildcardHosts,
  '127.0.0.1',
  '::1',
  'localhost',
};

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
        !_wildcardHosts.contains(parsed.host.toLowerCase()) ||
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

/// Builds dialable peer URLs for [host] from [network]'s wildcard listeners
/// (falling back to dialable listeners when no wildcard listener exists).
List<Uri> synthesizeListenersForHost(Network network, String host) {
  final trimmed = host.trim();
  if (trimmed.isEmpty || _undialable(trimmed) || !shareableHost(trimmed)) {
    return const [];
  }
  final isIpv6 = InternetAddress.tryParse(trimmed)?.type == InternetAddressType.IPv6;
  final wildcards = wildcardListenersOf(network);
  final templates = wildcards.isNotEmpty
      ? wildcards
      : dialableListenersOf(network);
  final seen = <Uri>{};
  final result = <Uri>[];
  for (final template in templates) {
    if (isIpv6 && template.host == '0.0.0.0') continue;
    final candidate = Uri(
      scheme: template.scheme,
      host: trimmed,
      port: template.hasPort ? template.port : null,
      path: template.path.isEmpty ? null : template.path,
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

bool _undialable(String host) {
  final lower = host.toLowerCase();
  return _undialableHosts.contains(lower) ||
      lower.startsWith('127.') ||
      lower.startsWith('::ffff:127.');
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
