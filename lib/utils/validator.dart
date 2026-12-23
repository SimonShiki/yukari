import 'dart:io';

import 'package:yukari_core/diagnostics/acl_validator.dart';
import 'package:yukari_core/diagnostics/validation_rules.dart' as core_rules;
import 'package:yukari_core/models/network.dart';
import 'package:yukari_core/models/network_components.dart';
import 'package:yukari_core/models/node.dart';
import 'package:yukari_core/utils/dns_name.dart';
import 'package:yukari_core/utils/line_formats.dart';

import '../signals/locale.dart';

// Form validators: each returns an error message, or null when the input is
// valid. Validators of optional values accept empty input.

String? validateNetworkName(String value, Iterable<String> takenNames) {
  final name = value.trim();
  if (name.isEmpty) return l10n.value.validationNetworkEmpty;
  if (takenNames.contains(name)) return l10n.value.validationNetworkExists;
  return null;
}

String? validateHostname(String value) =>
    core_rules.isValidHostname(value)
        ? null
        : l10n.value.validationHostnameLength;

String? validateCidr(String value, InternetAddressType type) {
  if (core_rules.isValidCidr(value, type)) return null;
  return type == InternetAddressType.IPv4
      ? l10n.value.validationIpv4Cidr
      : l10n.value.validationIpv6Cidr;
}

/// A non-empty IPv4 or IPv6 CIDR such as `192.168.1.0/24` or `fd00::/64`.
String? validateAnyCidr(String value) {
  final trimmed = value.trim();
  if (trimmed.isNotEmpty &&
      (core_rules.isValidCidr(trimmed, InternetAddressType.IPv4) ||
          core_rules.isValidCidr(trimmed, InternetAddressType.IPv6))) {
    return null;
  }
  return l10n.value.validationCidr(value);
}

/// A DHCP IPv4 subnet must be a network address with at least two usable
/// host addresses, as required by EasyTier's DHCP allocator.
String? validateDhcpIpv4Cidr(String value) {
  if (value.isEmpty) return null;
  final prefix = core_rules.ipv4NetworkPrefix(value);
  if (prefix == null) return l10n.value.validationIpv4Network(value);
  return prefix <= 30 ? null : l10n.value.validationDhcpIpv4Cidr;
}

/// An IPv6 network such as `fd00::/64`, without host bits.
String? validateIpv6Network(String value) =>
    core_rules.ipv6NetworkPrefix(value) != null
    ? null
    : l10n.value.validationIpv6Network(value);

/// A DHCPv6 subnet must be an IPv6 network address with prefix `/0` to `/126`.
String? validateDhcpIpv6Cidr(String value) {
  if (value.isEmpty) return null;
  final prefix = core_rules.ipv6NetworkPrefix(value);
  if (prefix == null) return l10n.value.validationIpv6Network(value);
  return prefix <= 126 ? null : l10n.value.validationDhcpIpv6Cidr;
}

String? validateIntRange(String value, String label, int min, int max) =>
    core_rules.isValidIntRange(value, min, max)
    ? null
    : l10n.value.validationRange(label, min.toString(), max.toString());

String? validatePort(String value, {bool allowZero = false}) => validateIntRange(
  value,
  l10n.value.networkPort,
  allowZero ? 0 : 1,
  65535,
);

/// An IP address or a DNS name.
String? validateHost(String value) {
  final host = value.trim();
  if (host.isEmpty) return l10n.value.validationHostEmpty;
  return core_rules.isValidHost(host) ? null : l10n.value.validationHost;
}

/// Whether [value] is a DNS zone such as `et.net.`: dotted labels that each
/// start and end with a letter or digit, and an optional trailing dot.
/// A DNS domain such as `et.net.`.
String? validateDnsZone(String value) =>
    core_rules.isValidDnsZoneText(value) ? null : l10n.value.validationDns;

/// A static DNS zone origin: non-empty, valid non-root DNS name, unique among
/// [existingOrigins].
String? validateDnsOrigin(
  String value, {
  Iterable<String> existingOrigins = const [],
}) {
  final origin = value.trim();
  if (origin.isEmpty) return l10n.value.validationDnsOriginEmpty;
  if (!core_rules.isValidDnsZoneText(origin)) {
    return l10n.value.validationDns;
  }
  if (existingOrigins.length >= maxStaticDnsZones) {
    return l10n.value.validationDnsZoneLimit;
  }
  final normalized = normalizeDnsName(origin);
  if (existingOrigins.any((existing) => normalizeDnsName(existing) == normalized)) {
    return l10n.value.validationDnsOriginExists;
  }
  return null;
}

/// A DNS record owner name (`@`, `*`, relative owner labels, or FQDN).
String? validateDnsRecordName(String value) {
  final name = value.trim();
  if (name.isEmpty) return l10n.value.validationDnsRecordNameEmpty;
  return core_rules.isValidDnsRecordName(name)
      ? null
      : l10n.value.validationDnsRecordName;
}

/// Validates a static DNS record's presentation RDATA value for [type].
String? validateDnsRecordValue(String value, DnsRecordType type) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return l10n.value.validationDnsRecordValueEmpty;
  if (core_rules.isValidDnsRecordValue(trimmed, type)) return null;
  if (type == DnsRecordType.a) return l10n.value.validationDnsRecordIpv4;
  if (type == DnsRecordType.aaaa) return l10n.value.validationDnsRecordIpv6;
  return l10n.value.validationDns;
}

/// Validates an optional DNS TTL value (`0` to `2147483647` seconds).
String? validateDnsTtl(String value) =>
    validateOptionalIntRange(value, l10n.value.advancedDnsTtl, 0, 2147483647);

/// A complete peer connection URL, including an optional path and query.
String? validateNodeUrl(String value) {
  final trimmed = value.trim();
  final url = Uri.tryParse(trimmed);
  if (url == null || !isValidNodeUrl(trimmed, url)) {
    return l10n.value.validationNodeUrl;
  }
  return validateHost(url.host);
}

String? validateSocks5Proxy(String value) =>
    core_rules.isValidSocks5Proxy(value) ? null : l10n.value.validationSocks;

/// Every non-empty line passes [validateLine].
String? validateLines(
  String value,
  String? Function(String line) validateLine,
) {
  for (final line in splitLines(value)) {
    if (validateLine(line) case final error?) return error;
  }
  return null;
}

/// A `host[:port]` STUN server.
String? validateStunServer(String value) =>
    core_rules.isValidStunServer(value) ? null : l10n.value.validationStun(value);

String? validateOptionalIntRange(
  String value,
  String label,
  int min,
  int max,
) => value.trim().isEmpty ? null : validateIntRange(value, label, min, max);

String? validateIp(String value) =>
    core_rules.isValidIp(value) ? null : l10n.value.validationIp(value);

/// A non-empty IPv4/IPv6 address or CIDR literal.
String? validateIpOrCidr(String value) {
  final trimmed = value.trim();
  return core_rules.isValidIpOrCidr(trimmed)
      ? null
      : l10n.value.validationIpOrCidr(value);
}

/// An IPv4 network such as `10.0.0.0/24`, without host bits.
String? validateIpv4Network(String value) =>
    core_rules.ipv4NetworkPrefix(value) != null
    ? null
    : l10n.value.validationIpv4Network(value);

/// `cidr` or `cidr->mapped_cidr` of the same size.
String? validateProxyNetwork(String value) {
  final proxy = parseProxyNetwork(value);
  final mapped = proxy.mappedCidr;
  final cidrPrefix = core_rules.ipv4NetworkPrefix(proxy.cidr);
  if (cidrPrefix == null) return l10n.value.validationIpv4Network(proxy.cidr);
  if (mapped == null) return null;
  final mappedPrefix = core_rules.ipv4NetworkPrefix(mapped);
  if (mappedPrefix == null) return l10n.value.validationIpv4Network(mapped);
  return mappedPrefix == cidrPrefix
      ? null
      : l10n.value.validationMappedNetwork(value);
}

/// An IP address with port, e.g. `0.0.0.0:22022` or `[::]:22022`.
String? validateSocketAddress(String value) =>
    core_rules.isValidSocketAddress(value)
    ? null
    : l10n.value.validationSocket;

/// `proto://bind_address/destination_address`.
String? validatePortForward(String value) =>
    core_rules.isValidPortForward(value)
    ? null
    : l10n.value.validationPortForward(value);

/// A port such as `80`, or a range such as `8000-9000`.
String? validatePortRange(String value) =>
    core_rules.isValidPortRange(value)
    ? null
    : l10n.value.validationPortRange(value);

String? validatePrivateKey(String value) =>
    core_rules.isValidPrivateKey(value)
    ? null
    : l10n.value.validationPrivateKey;

String? validateDnsZones(Iterable<DnsZone> zones) {
  if (zones.length > maxStaticDnsZones) {
    return l10n.value.validationDnsZoneLimit;
  }
  final seen = <String>[];
  for (final zone in zones) {
    final originError = validateDnsOrigin(zone.origin, existingOrigins: seen);
    if (originError != null) return originError;
    seen.add(zone.origin);
    if (zone.ttl case final int ttl) {
      final ttlError = validateDnsTtl('$ttl');
      if (ttlError != null) return ttlError;
    }
    for (final record in zone.records) {
      final nameError = validateDnsRecordName(record.name);
      if (nameError != null) return nameError;
      final valueError = validateDnsRecordValue(record.value, record.type);
      if (valueError != null) return valueError;
      if (record.ttl case final int ttl) {
        final ttlError = validateDnsTtl('$ttl');
        if (ttlError != null) return ttlError;
      }
    }
  }
  return null;
}

/// First invalid value among those the network editor validates field by
/// field, or null. Used for networks that arrive whole, such as imports.
String? validateNetwork(Network network) {
  String? each(Iterable<String> values, String? Function(String) validate) =>
      values.map(validate).nonNulls.firstOrNull;
  final flags = network.flags;
  return validateHostname(network.hostname ?? '') ??
      validateCidr(network.ipv4 ?? '', InternetAddressType.IPv4) ??
      validateDhcpIpv4Cidr(network.dhcpIpv4Cidr ?? '') ??
      validateCidr(network.ipv6 ?? '', InternetAddressType.IPv6) ??
      validateDhcpIpv6Cidr(network.dhcpIpv6Cidr ?? '') ??
      validateSocks5Proxy(network.socks5Proxy?.toString() ?? '') ??
      validateIntRange('${flags.mtu}', 'MTU', 576, 65535) ??
      validateIntRange(
        '${flags.multiThreadCount}',
        l10n.value.advancedThreadCountName,
        1,
        256,
      ) ??
      validateDnsZone(network.effectiveDnsDomain) ??
      validateDnsZones(network.dns?.zones ?? const []) ??
      each(
        network.proxyNetworks.map(formatProxyNetwork),
        validateProxyNetwork,
      ) ??
      each(network.routes, validateIpv4Network) ??
      each(network.exitNodes, validateIp) ??
      each(network.portForwards.map(formatPortForward), validatePortForward) ??
      each([
        ...network.tcpWhitelist,
        ...network.udpWhitelist,
      ], validatePortRange) ??
      each([
        ...network.stunServers,
        ...network.tcpStunServers,
        ...network.stunServersV6,
      ], validateStunServer) ??
      validateCidr(
        network.ipv6PublicAddressPrefix ?? '',
        InternetAddressType.IPv6,
      ) ??
      (network.vpnPortal == null
          ? null
          : validateSocketAddress(network.vpnPortal!.wireguardListen)) ??
      (network.acl == null
          ? null
          : validateAclConfig(network.acl!).firstOrNull?.message) ??
      validatePrivateKey(network.secureMode?.localPrivateKey ?? '');
}
