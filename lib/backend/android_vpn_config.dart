import 'package:flutter/foundation.dart' show listEquals;
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/system/magic_dns.dart';

import 'android_vpn_ip.dart';

export 'android_vpn_ip.dart'
    show cidrsOverlap, ipNetworkCidr, parseAssignedAddresses;

const _magicDnsRoute = '$magicDnsServer/32';
const _defaultIpv4Route = '0.0.0.0/0';

/// One TUN-enabled network participating in Android's shared VPN interface.
final class AndroidVpnMember {
  const AndroidVpnMember({
    required this.id,
    required this.network,
    this.assignedIpv4,
    this.assignedIpv6,
  });

  final String id;
  final Network network;
  final String? assignedIpv4;
  final String? assignedIpv6;

  AndroidVpnMember withAssignedAddresses({String? ipv4, String? ipv6}) =>
      AndroidVpnMember(
        id: id,
        network: network,
        assignedIpv4: ipv4 ?? assignedIpv4,
        assignedIpv6: ipv6 ?? assignedIpv6,
      );

  /// The virtual IPv4/IPv6 host CIDRs configured or assigned for this member.
  List<String> get effectiveAddresses {
    final result = <String>[];
    final ipv4 = _effectiveIpv4();
    if (ipv4 != null) result.add(ipv4);
    final ipv6 = _effectiveIpv6();
    if (ipv6 != null) result.add(ipv6);
    return result;
  }

  /// Network routes owned by this member.
  List<String> get claimedRoutes => [
    for (final address in effectiveAddresses) ipNetworkCidr(address),
    for (final proxy in network.proxyNetworks) ipNetworkCidr(proxy.cidr),
    if (network.routes.isNotEmpty)
      for (final route in network.routes) ipNetworkCidr(route)
    else if (network.exitNodes.isNotEmpty)
      _defaultIpv4Route,
  ];

  String? _effectiveIpv4() {
    if (assignedIpv4 case final ipv4? when ipv4.isNotEmpty) {
      return ensureCidr(ipv4, defaultPrefix: 24);
    }
    if (network.ipv4 case final ipv4? when ipv4.isNotEmpty) {
      return ensureCidr(ipv4, defaultPrefix: 24);
    }
    if (network.dhcp) return bootstrapDhcpIpv4(network.dhcpIpv4Cidr);
    if ((network.ipv6 == null || network.ipv6!.isEmpty) &&
        (assignedIpv6 == null || assignedIpv6!.isEmpty)) {
      return !network.dhcpv6 ? bootstrapDhcpIpv4(network.dhcpIpv4Cidr) : null;
    }
    return null;
  }

  String? _effectiveIpv6() {
    if (assignedIpv6 case final ipv6? when ipv6.isNotEmpty) {
      return ensureCidr(ipv6, defaultPrefix: 64);
    }
    if (network.ipv6 case final ipv6? when ipv6.isNotEmpty) {
      return ensureCidr(ipv6, defaultPrefix: 64);
    }
    if (network.dhcpv6) return bootstrapDhcpIpv6(network.dhcpIpv6Cidr);
    return null;
  }
}

/// The aggregated VPN interface configuration for one or more Android TUN networks.
final class AndroidVpnConfig {
  const AndroidVpnConfig({
    required this.networkNames,
    required this.addresses,
    required this.mtu,
    required this.routes,
    this.dns,
    this.appProxyMode = AppProxyMode.all,
    this.appProxyPackages = const [],
  });

  final List<String> networkNames;
  final List<String> addresses;
  final int mtu;
  final List<String> routes;
  final String? dns;
  final AppProxyMode appProxyMode;
  final List<String> appProxyPackages;

  @override
  bool operator ==(Object other) =>
      other is AndroidVpnConfig &&
      mtu == other.mtu &&
      dns == other.dns &&
      appProxyMode == other.appProxyMode &&
      listEquals(addresses, other.addresses) &&
      listEquals(routes, other.routes) &&
      listEquals(appProxyPackages, other.appProxyPackages);

  @override
  int get hashCode => Object.hash(
    mtu,
    dns,
    appProxyMode,
    Object.hashAll(addresses),
    Object.hashAll(routes),
    Object.hashAll(appProxyPackages),
  );
}

/// Builds the single-network VPN request for [network].
AndroidVpnConfig androidVpnRequest(
  Network network, {
  String id = '',
  AppProxyConfig appProxy = const AppProxyConfig(),
}) => buildAndroidVpnConfig([
  AndroidVpnMember(id: id, network: network),
], appProxy: appProxy);

/// Aggregates [members] into one Android `VpnService` configuration.
AndroidVpnConfig buildAndroidVpnConfig(
  Iterable<AndroidVpnMember> members, {
  AppProxyConfig appProxy = const AppProxyConfig(),
}) {
  final addresses = <String>{};
  final routes = <String>{};
  final names = <String>[];
  var magicDns = false;
  int? minMtu;

  for (final member in members) {
    names.add(member.network.networkName);
    addresses.addAll(member.effectiveAddresses);
    routes.addAll(member.claimedRoutes);
    magicDns |= magicDnsRequested(member.network.flags);
    final mtu = member.network.flags.mtu;
    if (minMtu == null || mtu < minMtu) minMtu = mtu;
  }
  if (magicDns) routes.add(_magicDnsRoute);

  return AndroidVpnConfig(
    networkNames: names,
    addresses: addresses.toList()..sort(),
    mtu: minMtu ?? 1420,
    routes: routes.toList()..sort(),
    dns: magicDns ? magicDnsServer : null,
    appProxyMode: appProxy.mode,
    appProxyPackages: appProxy.activePackages,
  );
}

String? _magicDnsConflict(Iterable<String> routes) {
  for (final route in routes) {
    if (route != _defaultIpv4Route && cidrsOverlap(_magicDnsRoute, route)) {
      return 'Route $route overlaps with shared Magic DNS route';
    }
  }
  return null;
}

/// Returns a conflict description when [candidate] overlaps an existing route.
String? findVpnRouteConflict(
  Iterable<AndroidVpnMember> existing,
  AndroidVpnMember candidate,
) {
  final candidateRoutes = candidate.claimedRoutes;
  final magicDnsInUse =
      magicDnsRequested(candidate.network.flags) ||
      existing.any((member) => magicDnsRequested(member.network.flags));

  if (magicDnsInUse) {
    if (_magicDnsConflict(candidateRoutes) case final error?) return error;
  }
  for (final member in existing) {
    if (member.id == candidate.id) continue;
    final existingRoutes = member.claimedRoutes;
    for (final existingRoute in existingRoutes) {
      for (final candidateRoute in candidateRoutes) {
        if (cidrsOverlap(existingRoute, candidateRoute)) {
          return 'Route $candidateRoute overlaps with $existingRoute '
              'owned by ${member.network.networkName}';
        }
      }
    }
    if (magicDnsInUse) {
      if (_magicDnsConflict(existingRoutes) case final error?) return error;
    }
  }
  return null;
}
