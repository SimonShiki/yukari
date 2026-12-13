import 'dart:io';
import 'dart:typed_data';

import 'package:yukari_core/diagnostics/validation_rules.dart';
import 'package:yukari_core/models/network.dart';

/// Masks host bits off an IPv4 CIDR (e.g. `10.144.144.1/24` -> `10.144.144.0/24`)
/// for DHCP pool derivation, returning null when invalid or prefix > 30.
String? deriveIpv4SubnetCidr(String? hostCidr) {
  final trimmed = hostCidr?.trim() ?? '';
  if (trimmed.isEmpty) return null;
  final parts = trimmed.split('/');
  if (parts.length != 2) return null;
  final address = InternetAddress.tryParse(parts[0]);
  final prefix = parseDecimalInt(parts[1]);
  if (address?.type != InternetAddressType.IPv4 ||
      prefix == null ||
      prefix < 0 ||
      prefix > 30) {
    return null;
  }
  if (prefix == 0) return '0.0.0.0/0';
  final bits = ByteData.sublistView(address!.rawAddress).getUint32(0);
  final hostMask = (1 << (32 - prefix)) - 1;
  final networkBits = bits & (~hostMask & 0xFFFFFFFF);
  final out = Uint8List(4)..buffer.asByteData().setUint32(0, networkBits);
  return '${InternetAddress.fromRawAddress(out).address}/$prefix';
}

/// Masks host bits off an IPv6 CIDR (e.g. `fd00::1/64` -> `fd00::/64`) for
/// DHCPv6 pool derivation, returning null when invalid or prefix > 126.
String? deriveIpv6SubnetCidr(String? hostCidr) {
  final trimmed = hostCidr?.trim() ?? '';
  if (trimmed.isEmpty) return null;
  final parts = trimmed.split('/');
  if (parts.length != 2) return null;
  final address = InternetAddress.tryParse(parts[0]);
  final prefix = parseDecimalInt(parts[1]);
  if (address?.type != InternetAddressType.IPv6 ||
      prefix == null ||
      prefix < 0 ||
      prefix > 126) {
    return null;
  }
  if (prefix == 0) return '::/0';
  var bits = address!.rawAddress.fold(
    BigInt.zero,
    (acc, byte) => (acc << 8) | BigInt.from(byte),
  );
  final shift = 128 - prefix;
  bits = (bits >> shift) << shift;
  final out = Uint8List(16);
  for (var i = 15; i >= 0; i--) {
    out[i] = (bits & BigInt.from(0xFF)).toInt();
    bits = bits >> 8;
  }
  return '${InternetAddress.fromRawAddress(out).address}/$prefix';
}

/// Computes the receiver's DHCP / DHCPv6 address family settings from [network]
/// without copying the sender's static host IP.
({bool dhcp, String? dhcpIpv4Cidr, bool dhcpv6, String? dhcpIpv6Cidr})
effectiveAddressFamilyOf(Network network) {
  final bool dhcp;
  final String? dhcpIpv4Cidr;
  if (network.dhcp) {
    dhcp = true;
    dhcpIpv4Cidr = _validDhcpIpv4(network.dhcpIpv4Cidr);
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
    dhcpIpv6Cidr = _validDhcpIpv6(network.dhcpIpv6Cidr);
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

String? _validDhcpIpv4(String? raw) {
  final text = raw?.trim() ?? '';
  if (text.isEmpty) return null;
  final prefix = ipv4NetworkPrefix(text);
  return prefix != null && prefix <= 30 ? text : null;
}

String? _validDhcpIpv6(String? raw) {
  final text = raw?.trim() ?? '';
  if (text.isEmpty) return null;
  final prefix = ipv6NetworkPrefix(text);
  return prefix != null && prefix <= 126 ? text : null;
}
