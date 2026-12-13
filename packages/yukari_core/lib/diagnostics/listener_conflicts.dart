import 'dart:io';

import '../models/models.dart';
import '../utils/redact_uri.dart';
import 'validation_rules.dart';

/// Default local listener port used by EasyTier.
const int defaultListenerPort = 11010;

/// Default wildcard host for local listeners.
const String defaultListenerHost = '0.0.0.0';

enum TransportFamily { tcp, udp }

/// A local port/binding conflict with either the current network
/// ([networkName] is null) or another saved network.
final class ListenerConflict {
  const ListenerConflict({this.networkName});

  final String? networkName;
}

/// A named local socket binding extracted from a [Network].
final class LocalBinding {
  const LocalBinding(this.family, this.host, this.port, {required this.source});

  final TransportFamily family;
  final String host;
  final int port;
  final String source;

  String get formatted => formatListenerUri(family.name, host, port);
}

TransportFamily? transportFamilyOf(String scheme) =>
    switch (scheme.toLowerCase()) {
      'tcp' || 'ws' || 'wss' => TransportFamily.tcp,
      'udp' || 'quic' || 'wg' => TransportFamily.udp,
      _ => null,
    };

int _effectivePort(String scheme, int? port) {
  if (port != null) return port;
  return switch (scheme.toLowerCase()) {
    'ws' => 80,
    'wss' => 443,
    _ => 0,
  };
}

LocalBinding? bindingFromListener(String raw, {String? source}) {
  final parsed = parseListenerUri(raw);
  if (parsed == null) return null;
  final family = transportFamilyOf(parsed.scheme);
  final port = _effectivePort(parsed.scheme, parsed.port);
  if (family == null || port <= 0 || port > 65535) return null;
  return LocalBinding(family, parsed.host, port, source: source ?? raw);
}

LocalBinding? _bindingFromSocket(
  TransportFamily family,
  String address, {
  required String source,
}) {
  final trimmed = address.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse('http://$trimmed');
  if (uri == null || !uri.hasPort || uri.port <= 0 || uri.port > 65535) {
    return null;
  }
  return LocalBinding(family, uri.host, uri.port, source: source);
}

List<LocalBinding> localBindingsOf(
  Network network, {
  String? excludeOneListener,
}) {
  final result = <LocalBinding>[];
  var excluded = false;
  for (final listener in network.listeners) {
    if (!excluded &&
        excludeOneListener != null &&
        listener == excludeOneListener) {
      excluded = true;
      continue;
    }
    if (bindingFromListener(
          listener,
          source: 'listener:${redactUriString(listener)}',
        )
        case final binding?) {
      result.add(binding);
    }
  }
  final quicPort = network.flags.quicListenPort;
  if (quicPort != null && quicPort > 0 && quicPort <= 65535) {
    result.add(
      LocalBinding(
        TransportFamily.udp,
        defaultListenerHost,
        quicPort,
        source: 'flags.quic_listen_port:$quicPort',
      ),
    );
  }
  final portal = network.vpnPortal;
  if (portal != null && portal.enabled) {
    if (_bindingFromSocket(
          TransportFamily.udp,
          portal.wireguardListen,
          source: 'vpn_portal:${portal.wireguardListen}',
        )
        case final binding?) {
      result.add(binding);
    }
  }
  final socks = network.socks5Proxy;
  if (socks != null && socks.hasPort && socks.port > 0 && socks.port <= 65535) {
    result.add(
      LocalBinding(
        TransportFamily.tcp,
        socks.host,
        socks.port,
        source: 'socks5_proxy:${redactUriCredentials(socks)}',
      ),
    );
  }
  for (final forward in network.portForwards) {
    final family = transportFamilyOf(forward.protocol);
    if (family == null) continue;
    if (_bindingFromSocket(
          family,
          forward.bindAddress,
          source: 'port_forward:${forward.protocol}://${forward.bindAddress}',
        )
        case final binding?) {
      result.add(binding);
    }
  }
  return result;
}

String _stripBrackets(String host) {
  final trimmed = host.trim();
  if (trimmed.startsWith('[') && trimmed.endsWith(']') && trimmed.length >= 2) {
    return trimmed.substring(1, trimmed.length - 1);
  }
  return trimmed;
}

bool _isAllZero(InternetAddress ip) => ip.rawAddress.every((b) => b == 0);

InternetAddress? _parseConflictAddress(String raw) {
  final ip = InternetAddress.tryParse(raw);
  if (ip == null) return null;
  if (ip.type == InternetAddressType.IPv6) {
    final bytes = ip.rawAddress;
    // Unwrap IPv4-mapped IPv6 (`::ffff:a.b.c.d`) so it matches IPv4 bindings.
    final isV4Mapped =
        bytes.length == 16 &&
        bytes.take(10).every((b) => b == 0) &&
        bytes[10] == 0xff &&
        bytes[11] == 0xff;
    if (isV4Mapped) {
      return InternetAddress.fromRawAddress(bytes.sublist(12));
    }
  }
  return ip;
}

String _normalizeHostName(String host) {
  final lower = host.toLowerCase();
  return lower.endsWith('.') ? lower.substring(0, lower.length - 1) : lower;
}

bool _isLocalhost(String host, InternetAddress? ip) {
  if (ip != null) return ip.isLoopback;
  return _normalizeHostName(host) == 'localhost';
}

bool _hostsConflict(String a, String b) {
  final normA = _stripBrackets(a);
  final normB = _stripBrackets(b);
  final ipA = _parseConflictAddress(normA);
  final ipB = _parseConflictAddress(normB);

  final v6WildA =
      ipA != null && ipA.type == InternetAddressType.IPv6 && _isAllZero(ipA);
  final v6WildB =
      ipB != null && ipB.type == InternetAddressType.IPv6 && _isAllZero(ipB);
  if (v6WildA || v6WildB) return true;

  final v4WildA =
      ipA != null && ipA.type == InternetAddressType.IPv4 && _isAllZero(ipA);
  final v4WildB =
      ipB != null && ipB.type == InternetAddressType.IPv4 && _isAllZero(ipB);
  if (v4WildA) return ipB == null || ipB.type != InternetAddressType.IPv6;
  if (v4WildB) return ipA == null || ipA.type != InternetAddressType.IPv6;

  if (ipA != null && ipB != null) {
    return ipA.type == ipB.type &&
        ipA.rawAddress.length == ipB.rawAddress.length &&
        List.generate(
          ipA.rawAddress.length,
          (i) => i,
        ).every((i) => ipA.rawAddress[i] == ipB.rawAddress[i]);
  }
  if (_isLocalhost(normA, ipA) && _isLocalhost(normB, ipB)) {
    return true;
  }
  if (ipA == null && ipB == null) {
    return _normalizeHostName(normA) == _normalizeHostName(normB);
  }
  return false;
}

bool bindingsConflict(LocalBinding a, LocalBinding b) =>
    a.family == b.family && a.port == b.port && _hostsConflict(a.host, b.host);

/// Default TCP + UDP listeners on `0.0.0.0` at the first port >= 11010
/// that does not conflict with any binding in [existingNetworks].
List<String> defaultListeners(Iterable<Network> existingNetworks) {
  final existing = [for (final n in existingNetworks) ...localBindingsOf(n)];
  for (var port = defaultListenerPort; port <= 65535; port++) {
    final tcp = LocalBinding(
      TransportFamily.tcp,
      defaultListenerHost,
      port,
      source: 'default',
    );
    final udp = LocalBinding(
      TransportFamily.udp,
      defaultListenerHost,
      port,
      source: 'default',
    );
    final conflict = existing.any(
      (b) => bindingsConflict(tcp, b) || bindingsConflict(udp, b),
    );
    if (!conflict) {
      return [
        formatListenerUri('tcp', defaultListenerHost, port),
        formatListenerUri('udp', defaultListenerHost, port),
      ];
    }
  }
  return const [];
}

/// First port >= 11010 that does not conflict with [existingNetworks] for
/// [protocol] and [host].
int nextAvailableListenerPort(
  Iterable<Network> existingNetworks, {
  NodeProtocol protocol = NodeProtocol.tcp,
  String host = defaultListenerHost,
}) {
  final family = transportFamilyOf(protocol.name) ?? TransportFamily.tcp;
  final existing = [for (final n in existingNetworks) ...localBindingsOf(n)];
  for (var port = defaultListenerPort; port <= 65535; port++) {
    final candidate = LocalBinding(family, host, port, source: 'candidate');
    if (!existing.any((b) => bindingsConflict(candidate, b))) return port;
  }
  return defaultListenerPort;
}

/// Returns the first conflict for [candidate] against [currentNetwork]
/// (excluding one occurrence of [replacing]) and [otherNetworks], or null.
ListenerConflict? findListenerConflict(
  String candidate, {
  required Network? currentNetwork,
  required Iterable<Network> otherNetworks,
  String? replacing,
}) {
  final binding = bindingFromListener(candidate);
  if (binding == null) return null;
  if (currentNetwork != null) {
    final selfBindings = localBindingsOf(
      currentNetwork,
      excludeOneListener: replacing,
    );
    if (selfBindings.any((b) => bindingsConflict(binding, b))) {
      return const ListenerConflict();
    }
  }
  for (final other in otherNetworks) {
    if (localBindingsOf(other).any((b) => bindingsConflict(binding, b))) {
      return ListenerConflict(networkName: other.networkName);
    }
  }
  return null;
}
