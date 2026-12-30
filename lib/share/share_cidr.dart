import 'dart:io';

import 'package:yukari_core/diagnostics/validation_rules.dart';
import 'package:yukari_core/models/network.dart';

/// Masks host bits off an IPv4 CIDR (e.g. `10.144.144.1/24` -> `10.144.144.0/24`)
/// for DHCP pool derivation, returning null when invalid or prefix > 30.
String? deriveIpv4SubnetCidr(String? hostCidr) =>
    _deriveSubnetCidr(hostCidr, InternetAddressType.IPv4, maxPrefix: 30);

/// Masks host bits off an IPv6 CIDR (e.g. `fd00::1/64` -> `fd00::/64`) for
/// DHCPv6 pool derivation, returning null when invalid or prefix > 126.
String? deriveIpv6SubnetCidr(String? hostCidr) =>
    _deriveSubnetCidr(hostCidr, InternetAddressType.IPv6, maxPrefix: 126);

String? _deriveSubnetCidr(
  String? hostCidr,
  InternetAddressType type, {
  required int maxPrefix,
}) {
  final trimmed = hostCidr?.trim() ?? '';
  return trimmed.isEmpty
      ? null
      : maskCidrSubnet(trimmed, type, maxPrefix: maxPrefix);
}

/// Computes the receiver's DHCP / DHCPv6 address family settings from [network]
/// without copying the sender's static host IP.
({bool dhcp, String? dhcpIpv4Cidr, bool dhcpv6, String? dhcpIpv6Cidr})
effectiveAddressFamilyOf(Network network) {
  final bool dhcp;
  final String? dhcpIpv4Cidr;
  if (network.dhcp) {
    dhcp = true;
    dhcpIpv4Cidr = _validDhcpCidr(
      network.dhcpIpv4Cidr,
      InternetAddressType.IPv4,
      maxPrefix: 30,
    );
  } else if (deriveIpv4SubnetCidr(network.ipv4) case final derived?) {
    dhcp = true;
    dhcpIpv4Cidr = derived;
  } else if (network.ipv4 == null || network.ipv4!.trim().isEmpty) {
    dhcp = false;
    dhcpIpv4Cidr = null;
  } else {
    dhcp = true;
    dhcpIpv4Cidr = null;
  }

  final bool dhcpv6;
  final String? dhcpIpv6Cidr;
  if (network.dhcpv6) {
    dhcpv6 = true;
    dhcpIpv6Cidr = _validDhcpCidr(
      network.dhcpIpv6Cidr,
      InternetAddressType.IPv6,
      maxPrefix: 126,
    );
  } else if (deriveIpv6SubnetCidr(network.ipv6) case final derived?) {
    dhcpv6 = true;
    dhcpIpv6Cidr = derived;
  } else {
    dhcpv6 = false;
    dhcpIpv6Cidr = null;
  }

  return (
    dhcp: dhcp,
    dhcpIpv4Cidr: dhcpIpv4Cidr,
    dhcpv6: dhcpv6,
    dhcpIpv6Cidr: dhcpIpv6Cidr,
  );
}

String? _validDhcpCidr(
  String? raw,
  InternetAddressType type, {
  required int maxPrefix,
}) {
  final text = raw?.trim() ?? '';
  if (text.isEmpty) return null;
  final prefix = type == InternetAddressType.IPv4
      ? ipv4NetworkPrefix(text)
      : ipv6NetworkPrefix(text);
  return prefix != null && prefix <= maxPrefix ? text : null;
}
