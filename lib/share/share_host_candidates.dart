import 'dart:io';

import 'package:yukari_core/diagnostics/validation_rules.dart';
import 'package:yukari_core/models/models.dart';

import '../signals/backend.dart' as active;

import 'share_document.dart';

/// Where a suggested host address for direct connection came from.
enum HostCandidateKind { lan, publicIpv4 }

/// A suggested reachable address for the sender's own device.
typedef HostCandidate = ({String host, HostCandidateKind kind});

/// Discovers non-loopback, non-link-local IP addresses on local interfaces,
/// sorting private IPv4 LAN addresses first.
Future<List<HostCandidate>> detectLocalHostCandidates() async {
  final List<NetworkInterface> interfaces;
  try {
    interfaces = await NetworkInterface.list(includeLoopback: false);
  } on Object {
    return const [];
  }

  final seen = <String>{};
  final ipv4Private = <HostCandidate>[];
  final other = <HostCandidate>[];
  for (final iface in interfaces) {
    if (_isVirtualInterface(iface.name)) continue;
    for (final addr in iface.addresses) {
      if (isUndialableIp(addr)) continue;
      final host = addr.address.split('%').first;
      if (!shareableHost(host) || !seen.add(host)) continue;
      final candidate = (host: host, kind: HostCandidateKind.lan);
      if (addr.type == InternetAddressType.IPv4 && _isPrivateIpv4(addr)) {
        ipv4Private.add(candidate);
      } else {
        other.add(candidate);
      }
    }
  }
  return [...ipv4Private, ...other];
}

/// Probes STUN servers for the device's public IPv4 address, or null on failure.
Future<HostCandidate?> detectPublicHostCandidate({
  Future<NatProbe> Function()? probe,
}) async {
  try {
    final result = await (probe != null
        ? probe()
        : active.backend.value.probeNat());
    final host = result.publicAddress?.trim();
    if (host == null || host.isEmpty || !shareableHost(host)) return null;
    return (host: host, kind: HostCandidateKind.publicIpv4);
  } on Object {
    return null;
  }
}

bool _isVirtualInterface(String name) {
  final lower = name.toLowerCase();
  return lower.startsWith('tun') ||
      lower.startsWith('tap') ||
      lower.startsWith('utun') ||
      lower.startsWith('wg') ||
      lower.startsWith('docker') ||
      lower.startsWith('veth') ||
      lower.startsWith('br-') ||
      lower.startsWith('easytier') ||
      lower.startsWith('tailscale') ||
      lower.startsWith('zt') ||
      lower == 'lo' ||
      lower.startsWith('lo');
}

bool _isPrivateIpv4(InternetAddress addr) {
  final bytes = addr.rawAddress;
  if (bytes.length != 4) return false;
  final a = bytes[0];
  final b = bytes[1];
  return a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168);
}
