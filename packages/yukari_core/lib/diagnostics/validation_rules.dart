import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../models/network_components.dart';
import '../models/node.dart';
import '../utils/dns_name.dart';
import '../utils/line_formats.dart';

final _hostnamePattern = RegExp(
  r'^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)*\.?$',
);

final _allNumericLabelsPattern = RegExp(r'^\d+(?:\.\d+)*\.?$');

final _dnsOwnerLabelPattern = RegExp(
  r'^[A-Za-z0-9_]([A-Za-z0-9_-]*[A-Za-z0-9_])?$',
);

final _decimalDigitsPattern = RegExp(r'^\d+$');

/// Parses [value] as a strict unsigned base-10 integer (no sign/hex/spaces).
int? parseDecimalInt(String value) =>
    _decimalDigitsPattern.hasMatch(value) ? int.tryParse(value) : null;

bool isValidPort(int? port) => port != null && port >= 1 && port <= 65535;

bool isValidListenerPort(int? port) =>
    port != null && port >= 0 && port <= 65535;

bool isValidIp(String value) => InternetAddress.tryParse(value) != null;

/// Whether [value] is a non-empty IPv4/IPv6 address or CIDR literal without surrounding whitespace.
bool isValidIpOrCidr(String value) {
  if (value.isEmpty || value != value.trim()) return false;
  if (value.contains('/')) {
    return isValidCidr(value, InternetAddressType.IPv4) ||
        isValidCidr(value, InternetAddressType.IPv6);
  }
  return isValidIp(value);
}

bool isValidHostname(String value) => value.trim().length <= 32;

bool isValidIntRange(String value, int min, int max) {
  final number = int.tryParse(value.trim());
  return number != null && number >= min && number <= max;
}

bool isValidHost(String value) {
  final host = value.trim();
  if (host.isEmpty) return false;
  if (InternetAddress.tryParse(host) != null) return true;
  if (!_hostnamePattern.hasMatch(host)) return false;
  if (_allNumericLabelsPattern.hasMatch(host)) return false;
  final normalized = host.endsWith('.')
      ? host.substring(0, host.length - 1)
      : host;
  if (normalized.isEmpty || normalized.length > 253) return false;
  return normalized.split('.').every((label) => label.length <= 63);
}

bool isValidCidr(String value, InternetAddressType type) {
  if (value.isEmpty) return true;
  final parts = value.split('/');
  final address = parts.length == 2 ? InternetAddress.tryParse(parts[0]) : null;
  final prefix = parts.length == 2 ? parseDecimalInt(parts[1]) : null;
  final maxPrefix = type == InternetAddressType.IPv4 ? 32 : 128;
  return address?.type == type &&
      prefix != null &&
      prefix >= 0 &&
      prefix <= maxPrefix;
}

int? ipv4NetworkPrefix(String value) {
  final parts = value.split('/');
  final address = parts.length == 2 ? InternetAddress.tryParse(parts[0]) : null;
  final prefix = parts.length == 2 ? parseDecimalInt(parts[1]) : null;
  if (address?.type == InternetAddressType.IPv4 &&
      prefix != null &&
      prefix >= 0 &&
      prefix <= 32) {
    final bits = ByteData.sublistView(address!.rawAddress).getUint32(0);
    if (bits & ((1 << (32 - prefix)) - 1) == 0) return prefix;
  }
  return null;
}

int? ipv6NetworkPrefix(String value) {
  final parts = value.split('/');
  final address = parts.length == 2 ? InternetAddress.tryParse(parts[0]) : null;
  final prefix = parts.length == 2 ? parseDecimalInt(parts[1]) : null;
  if (address?.type == InternetAddressType.IPv6 &&
      prefix != null &&
      prefix >= 0 &&
      prefix <= 128) {
    final bits = address!.rawAddress.fold(
      BigInt.zero,
      (acc, byte) => (acc << 8) | BigInt.from(byte),
    );
    final shift = 128 - prefix;
    if ((bits >> shift) << shift == bits) return prefix;
  }
  return null;
}

/// Matches EasyTier's `DhcpConfig::<Ipv6Cidr>::from_cidr`: a host-bit-free
/// unicast subnet within `fc00::/7` or `2000::/3` with prefix length <= 126.
bool isValidDhcpIpv6Cidr(String value) {
  final prefix = ipv6NetworkPrefix(value);
  if (prefix == null || prefix > 126) return false;
  final raw = InternetAddress.tryParse(value.split('/').first)?.rawAddress;
  if (raw == null || raw.length != 16) return false;
  return (prefix >= 7 && (raw[0] & 0xFE) == 0xFC) ||
      (prefix >= 3 && (raw[0] & 0xE0) == 0x20);
}

bool isValidDnsZoneText(String value) {
  final text = value.trim();
  final name = normalizeDnsName(text);
  if (name.isEmpty || name.length > 253 || !_hostnamePattern.hasMatch(text)) {
    return false;
  }
  return name.split('.').every((label) => label.length <= 63);
}

bool isValidDnsRecordName(String value) {
  final name = value.trim();
  if (name.isEmpty) return false;
  if (name == '@' || name == '*') return true;
  if (name == '*.') return false;
  final trimmed = name.endsWith('.')
      ? name.substring(0, name.length - 1)
      : name;
  if (trimmed.isEmpty || trimmed.length > 253) return false;
  final labels = trimmed.split('.');
  for (var i = 0; i < labels.length; i++) {
    final label = labels[i];
    if (label.isEmpty || label.length > 63) return false;
    if (i == 0 && label == '*') continue;
    if (!_dnsOwnerLabelPattern.hasMatch(label)) return false;
  }
  return true;
}

bool isValidDnsRecordValue(String value, DnsRecordType type) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return false;
  if (type == DnsRecordType.a) {
    return InternetAddress.tryParse(trimmed)?.type == InternetAddressType.IPv4;
  }
  if (type == DnsRecordType.aaaa) {
    return InternetAddress.tryParse(trimmed)?.type == InternetAddressType.IPv6;
  }
  return _validDnsRdata(trimmed, type);
}

bool _validDnsRdata(String value, DnsRecordType type) {
  bool dnsName(String text) => text == '.' || isValidDnsZoneText(text);
  bool number(String text, [int max = 4294967295]) {
    final parsed = parseDecimalInt(text);
    return parsed != null && parsed >= 0 && parsed <= max;
  }

  bool txtStrings() {
    final pattern = RegExp(r'"((?:[^"\\]|\\.)*)"');
    if (!RegExp(r'^(?:"(?:[^"\\]|\\.)*"\s*)+$').hasMatch(value)) {
      return false;
    }
    return pattern
        .allMatches(value)
        .every((match) => utf8.encode(match.group(1)!).length <= 255);
  }

  final fields = value.split(RegExp(r'\s+'));
  return switch (type) {
    DnsRecordType.aname ||
    DnsRecordType.cname ||
    DnsRecordType.ns ||
    DnsRecordType.ptr => dnsName(value),
    DnsRecordType.mx =>
      fields.length == 2 && number(fields[0], 65535) && dnsName(fields[1]),
    DnsRecordType.srv =>
      fields.length == 4 &&
          fields.take(3).every((field) => number(field, 65535)) &&
          dnsName(fields[3]),
    DnsRecordType.txt => txtStrings(),
    DnsRecordType.soa =>
      fields.length == 7 &&
          dnsName(fields[0]) &&
          dnsName(fields[1]) &&
          fields.skip(2).every(number),
    _ => true,
  };
}

bool isValidStunServer(String value) {
  if (value.isEmpty || RegExp(r'\s').hasMatch(value) || value.endsWith(':')) {
    return false;
  }
  final url = Uri.tryParse('stun://$value');
  return url != null &&
      url.path.isEmpty &&
      !url.hasQuery &&
      !url.hasFragment &&
      url.userInfo.isEmpty &&
      isValidHost(url.host) &&
      (!url.hasPort || isValidPort(url.port));
}

bool isValidSocketAddress(String value) {
  final match = RegExp(r'^\[([^\]]+)\]:(\d+)$|^([^:\[\]]+):(\d+)$')
      .firstMatch(value.trim());
  if (match == null) return false;
  final address = InternetAddress.tryParse(match[1] ?? match[3] ?? '');
  final port = parseDecimalInt(match[2] ?? match[4] ?? '');
  return address != null &&
      (address.type == InternetAddressType.IPv6) == (match[1] != null) &&
      isValidPort(port);
}

bool isValidPortRange(String value) {
  final ports = value.split('-').map(parseDecimalInt).toList();
  if (ports.isEmpty ||
      ports.length > 2 ||
      ports.any((port) => !isValidPort(port))) {
    return false;
  }
  return ports.first! <= ports.last!;
}

bool isValidPrivateKey(String value) {
  if (value.isEmpty) return true;
  try {
    return base64.decode(value).length == 32;
  } on FormatException {
    return false;
  }
}

bool isValidSocks5Proxy(String value) {
  if (value.isEmpty) return true;
  if (RegExp(r'\s').hasMatch(value)) return false;
  final url = Uri.tryParse(value);
  return url != null &&
      url.scheme == 'socks5' &&
      url.hasAuthority &&
      isValidHost(url.host) &&
      url.path.isEmpty &&
      !url.hasQuery &&
      !url.hasFragment &&
      url.hasPort &&
      isValidPort(url.port);
}

bool isValidProxyNetwork(String value) {
  final proxy = parseProxyNetwork(value);
  final cidrPrefix = ipv4NetworkPrefix(proxy.cidr);
  if (cidrPrefix == null) return false;
  final mapped = proxy.mappedCidr;
  if (mapped == null) return true;
  return ipv4NetworkPrefix(mapped) == cidrPrefix;
}

bool isValidPortForward(String value) {
  final forward = parsePortForward(value);
  return forward != null &&
      isValidSocketAddress(forward.bindAddress) &&
      isValidSocketAddress(forward.destinationAddress);
}

final _listenerPortPattern = RegExp(
  r'^[A-Za-z][A-Za-z0-9+.-]*://(?:\[[^\]]+\]|[^:/?#]+):(\d+)(?=[/?#]|$)',
);

final _listenerEmptyPortPattern = RegExp(
  r'^[A-Za-z][A-Za-z0-9+.-]*://(?:\[[^\]]+\]|[^:/?#]+):(?=[/?#]|$)',
);

typedef ParsedListenerUri = ({String scheme, String host, int? port, Uri uri});

bool _hasValidListenerStructure(Uri uri) {
  if (!uri.hasScheme ||
      !uri.hasAuthority ||
      uri.userInfo.isNotEmpty ||
      uri.host.isEmpty ||
      uri.hasFragment) {
    return false;
  }
  final scheme = uri.scheme.toLowerCase();
  if (!NodeProtocol.values.any((p) => p.name == scheme)) return false;
  if (!isValidHost(uri.host)) return false;
  if (scheme != 'ws' && scheme != 'wss') {
    if (uri.path.isNotEmpty || uri.hasQuery) return false;
  }
  return true;
}

/// Parses [value] as an EasyTier listener URI, preserving explicit `:0` ports
/// that `dart:core`'s `Uri` otherwise drops.
ParsedListenerUri? parseListenerUri(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty || RegExp(r'\s').hasMatch(trimmed)) return null;
  if (_listenerEmptyPortPattern.hasMatch(trimmed)) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || !_hasValidListenerStructure(uri)) return null;
  final scheme = uri.scheme.toLowerCase();
  final portMatch = _listenerPortPattern.firstMatch(trimmed);
  if (portMatch != null) {
    final port = parseDecimalInt(portMatch.group(1)!);
    if (!isValidListenerPort(port)) return null;
    return (scheme: scheme, host: uri.host, port: port, uri: uri);
  }
  if (scheme == 'ws' || scheme == 'wss') {
    return (scheme: scheme, host: uri.host, port: null, uri: uri);
  }
  return null;
}

/// Formats a listener URI string, bracketing IPv6 literals and preserving `:0`.
String formatListenerUri(String scheme, String host, int port) {
  final trimmedHost = host.trim();
  final formattedHost =
      trimmedHost.contains(':') && !trimmedHost.startsWith('[')
      ? '[$trimmedHost]'
      : trimmedHost;
  return '${scheme.toLowerCase()}://$formattedHost:$port';
}

bool isValidListenerString(String value, {bool allowDynamicPort = true}) {
  final parsed = parseListenerUri(value);
  if (parsed == null) return false;
  if (parsed.port == 0) return allowDynamicPort;
  return true;
}

bool isValidListenerUri(Uri uri, {bool allowDynamicPort = true}) {
  if (!_hasValidListenerStructure(uri)) return false;
  if (uri.hasPort) {
    return allowDynamicPort
        ? isValidListenerPort(uri.port)
        : isValidPort(uri.port);
  }
  final scheme = uri.scheme.toLowerCase();
  return scheme == 'ws' || scheme == 'wss';
}
