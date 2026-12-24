import 'dart:io';

import '../models/network.dart';
import '../models/network_components.dart';
import '../models/node.dart';
import '../utils/dns_name.dart';
import '../utils/easytier_config_serializer.dart';
import '../utils/line_formats.dart';
import '../utils/redact_uri.dart';
import 'acl_validator.dart';
import 'validation_rules.dart';

/// A structured configuration validation issue.
final class ValidationIssue {
  const ValidationIssue({
    required this.category,
    required this.field,
    required this.message,
  });

  /// One of `syntax`, `field`, `conflict`, or `policy`.
  final String category;
  final String field;
  final String message;

  Map<String, Object?> toJson() => {
    'category': category,
    'field': field,
    'message': message,
  };
}

/// Validates all fields of [network] in pure Dart without Flutter/l10n.
List<ValidationIssue> validateNetworkFields(Network network) {
  final issues = <ValidationIssue>[];
  void add(String field, String message) {
    issues.add(
      ValidationIssue(category: 'field', field: field, message: message),
    );
  }

  if (network.networkName.trim().isEmpty) {
    add('networkName', 'Network name cannot be empty');
  }
  if ((network.hostname ?? '').trim().length > 32) {
    add('hostname', 'Hostname must be 32 characters or fewer');
  }
  if (!isValidCidr(network.ipv4 ?? '', InternetAddressType.IPv4)) {
    add('ipv4', 'Invalid IPv4 CIDR: ${network.ipv4}');
  }
  if (network.dhcpIpv4Cidr case final cidr? when cidr.isNotEmpty) {
    final prefix = ipv4NetworkPrefix(cidr);
    if (prefix == null || prefix > 30) {
      add('dhcpIpv4Cidr', 'Invalid DHCP IPv4 CIDR (must be /0../30): $cidr');
    }
  }
  if (!isValidCidr(network.ipv6 ?? '', InternetAddressType.IPv6)) {
    add('ipv6', 'Invalid IPv6 CIDR: ${network.ipv6}');
  }
  if (network.dhcpIpv6Cidr case final cidr? when cidr.isNotEmpty) {
    final prefix = ipv6NetworkPrefix(cidr);
    if (prefix == null || prefix > 126) {
      add('dhcpIpv6Cidr', 'Invalid DHCPv6 CIDR (must be /0../126): $cidr');
    }
  }
  if (!isValidCidr(
    network.ipv6PublicAddressPrefix ?? '',
    InternetAddressType.IPv6,
  )) {
    add(
      'ipv6PublicAddressPrefix',
      'Invalid IPv6 public address prefix: ${network.ipv6PublicAddressPrefix}',
    );
  }
  if (!isValidSocks5Proxy(network.socks5Proxy?.toString() ?? '')) {
    final safeProxy = network.socks5Proxy == null
        ? null
        : redactUriCredentials(network.socks5Proxy!);
    add('socks5Proxy', 'Invalid SOCKS5 proxy URL: $safeProxy');
  }

  final flags = network.flags;
  if (flags.mtu < 576 || flags.mtu > 65535) {
    add('flags.mtu', 'MTU must be between 576 and 65535');
  }
  if (flags.multiThreadCount < 1 || flags.multiThreadCount > 256) {
    add('flags.multiThreadCount', 'Thread count must be between 1 and 256');
  }
  if (flags.quicListenPort case final quicPort? when !isValidPort(quicPort)) {
    add('flags.quicListenPort', 'QUIC listen port must be between 1 and 65535');
  }
  if (flags.foreignRelayBpsLimit case final limit? when limit < 1) {
    add(
      'flags.foreignRelayBpsLimit',
      'Foreign relay bandwidth limit must be at least 1 bps',
    );
  }
  if (flags.instanceReceiveBpsLimit case final limit? when limit < 1) {
    add(
      'flags.instanceReceiveBpsLimit',
      'Instance receive bandwidth limit must be at least 1 bps',
    );
  }
  if (flags.socketMark case final mark? when mark < 0 || mark > 0xffffffff) {
    add('flags.socketMark', 'Socket mark must be between 0 and 4294967295');
  }

  if (!isValidDnsZoneText(network.effectiveDnsDomain)) {
    add(
      'dns.domain',
      'Invalid Magic DNS domain: ${network.effectiveDnsDomain}',
    );
  }
  _validateDnsZones(network.dns?.zones ?? const [], add);

  for (final node in network.nodes) {
    final urlText = node.url.toString().trim();
    if (!isValidNodeUrl(urlText, node.url) || !isValidHost(node.url.host)) {
      add('nodes', 'Invalid peer URL: ${redactUriCredentials(node.url)}');
    }
  }
  for (final listener in network.listeners) {
    if (!isValidListenerString(listener)) {
      add('listeners', 'Invalid listener URI: ${redactUriString(listener)}');
    }
  }
  for (final mapped in network.mappedListeners) {
    if (!isValidListenerUri(mapped, allowDynamicPort: false)) {
      add(
        'mappedListeners',
        'Invalid mapped listener URI: ${redactUriCredentials(mapped)}',
      );
    }
  }
  for (final proxy in network.proxyNetworks) {
    if (!isValidProxyNetwork(formatProxyNetwork(proxy))) {
      add(
        'proxyNetworks',
        'Invalid proxy network: ${formatProxyNetwork(proxy)}',
      );
    }
  }
  for (final route in network.routes) {
    if (ipv4NetworkPrefix(route) == null) {
      add('routes', 'Invalid IPv4 route network: $route');
    }
  }
  for (final exitNode in network.exitNodes) {
    if (InternetAddress.tryParse(exitNode) == null) {
      add('exitNodes', 'Invalid exit node IP: $exitNode');
    }
  }
  for (final forward in network.portForwards) {
    final text = formatPortForward(forward);
    if (!isValidPortForward(text)) {
      add('portForwards', 'Invalid port forward: $text');
    }
  }
  if (network.acl case final acl?) {
    issues.addAll(validateAclConfig(acl));
  }
  for (final port in [...network.tcpWhitelist, ...network.udpWhitelist]) {
    if (!isValidPortRange(port)) {
      add('whitelist', 'Invalid port or range: $port');
    }
  }
  for (final stun in [
    ...network.stunServers,
    ...network.tcpStunServers,
    ...network.stunServersV6,
  ]) {
    if (!isValidStunServer(stun)) {
      add('stunServers', 'Invalid STUN server: $stun');
    }
  }
  if (network.vpnPortal case final portal?) {
    if (!isValidSocketAddress(portal.wireguardListen)) {
      add(
        'vpnPortal.wireguardListen',
        'Invalid WireGuard listen address: ${portal.wireguardListen}',
      );
    }
  }
  if (!isValidPrivateKey(network.secureMode?.localPrivateKey ?? '')) {
    add('secureMode.localPrivateKey', 'Private key must be 32-byte base64');
  }
  for (final cred in network.managedCredentials) {
    if (cred.id.trim().isEmpty) {
      add('managedCredentials.id', 'Managed credential ID cannot be empty');
    }
    if (cred.secret.trim().isEmpty) {
      add(
        'managedCredentials.secret',
        'Managed credential secret cannot be empty',
      );
    }
    if (cred.expiryUnix < 0) {
      add(
        'managedCredentials.expiryUnix',
        'Managed credential expiryUnix must be non-negative',
      );
    }
    for (final cidr in cred.allowedProxyCidrs) {
      if (cidr.isEmpty ||
          (!isValidCidr(cidr, InternetAddressType.IPv4) &&
              !isValidCidr(cidr, InternetAddressType.IPv6))) {
        add(
          'managedCredentials.allowedProxyCidrs',
          'Invalid allowed proxy CIDR: $cidr',
        );
      }
    }
  }

  try {
    network.toEasyTierToml(includeSecrets: false);
  } on StateError catch (error) {
    add('additionalConfiguration', error.message);
  } on Object catch (error) {
    add('additionalConfiguration', 'TOML serialization failed: $error');
  }

  return issues;
}

void _validateDnsZones(
  List<DnsZone> zones,
  void Function(String field, String message) add,
) {
  if (zones.length > maxStaticDnsZones) {
    add('dns.zones', 'Static DNS zones cannot exceed $maxStaticDnsZones');
  }
  final seen = <String>{};
  for (final zone in zones) {
    final origin = zone.origin.trim();
    if (origin.isEmpty || !isValidDnsZoneText(origin)) {
      add('dns.zones.origin', 'Invalid DNS zone origin: ${zone.origin}');
    } else if (!seen.add(normalizeDnsName(origin))) {
      add('dns.zones.origin', 'Duplicate DNS zone origin: ${zone.origin}');
    }
    if (zone.ttl case final ttl? when ttl < 0 || ttl > 2147483647) {
      add('dns.zones.ttl', 'DNS zone TTL out of range: $ttl');
    }
    for (final record in zone.records) {
      if (!isValidDnsRecordName(record.name)) {
        add(
          'dns.zones.records.name',
          'Invalid DNS record name: ${record.name}',
        );
      }
      if (!isValidDnsRecordValue(record.value, record.type)) {
        add(
          'dns.zones.records.value',
          'Invalid ${record.type.wireName} DNS record value: ${record.value}',
        );
      }
      if (record.ttl case final ttl? when ttl < 0 || ttl > 2147483647) {
        add('dns.zones.records.ttl', 'DNS record TTL out of range: $ttl');
      }
    }
  }
}
