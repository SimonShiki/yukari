import 'dart:io';
import 'dart:typed_data';

final _decimalDigitsPattern = RegExp(r'^\d+$');

int? parseDecimalInt(String value) =>
    _decimalDigitsPattern.hasMatch(value) ? int.tryParse(value) : null;

String stripIpBrackets(String host) {
  final t = host.trim();
  return t.length >= 2 && t.startsWith('[') && t.endsWith(']')
      ? t.substring(1, t.length - 1)
      : t;
}

bool isAllZeroIp(InternetAddress addr) => addr.rawAddress.every((b) => b == 0);

InternetAddress unwrapIpv4Mapped(InternetAddress addr) {
  if (addr.type != InternetAddressType.IPv6) return addr;
  final b = addr.rawAddress;
  return b.length == 16 &&
          b.take(10).every((x) => x == 0) &&
          b[10] == 0xff &&
          b[11] == 0xff
      ? InternetAddress.fromRawAddress(Uint8List.sublistView(b, 12, 16))
      : addr;
}

bool isUndialableIp(InternetAddress addr) {
  final t = unwrapIpv4Mapped(addr);
  return isAllZeroIp(t) || t.isLoopback || t.isLinkLocal || t.isMulticast;
}

typedef ParsedCidr = ({InternetAddress address, int prefix});

ParsedCidr? parseCidr(
  String value,
  InternetAddressType type, {
  int? maxPrefix,
}) {
  final parts = value.split('/');
  if (parts.length != 2) return null;
  final addr = InternetAddress.tryParse(parts[0]);
  final prefix = parseDecimalInt(parts[1]);
  final limit = maxPrefix ?? (type == InternetAddressType.IPv4 ? 32 : 128);
  return addr?.type == type && prefix != null && prefix >= 0 && prefix <= limit
      ? (address: addr!, prefix: prefix)
      : null;
}

bool isValidCidr(String value, InternetAddressType type) =>
    value.isEmpty || parseCidr(value, type) != null;

int ipv4Bits(InternetAddress address) =>
    ByteData.sublistView(address.rawAddress).getUint32(0);

BigInt _ipv6Bits(InternetAddress addr) =>
    addr.rawAddress.fold(BigInt.zero, (acc, b) => (acc << 8) | BigInt.from(b));

int? ipv4NetworkPrefix(String value) {
  final p = parseCidr(value, InternetAddressType.IPv4);
  if (p == null) return null;
  final mask = p.prefix == 0 ? 0xFFFFFFFF : (1 << (32 - p.prefix)) - 1;
  return ipv4Bits(p.address) & mask == 0 ? p.prefix : null;
}

int? ipv6NetworkPrefix(String value) {
  final p = parseCidr(value, InternetAddressType.IPv6);
  if (p == null) return null;
  final bits = _ipv6Bits(p.address);
  final shift = 128 - p.prefix;
  return (bits >> shift) << shift == bits ? p.prefix : null;
}

String? maskCidrSubnet(
  String value,
  InternetAddressType type, {
  int? maxPrefix,
}) {
  final p = parseCidr(value, type, maxPrefix: maxPrefix);
  if (p == null) return null;
  if (type == InternetAddressType.IPv4) {
    if (p.prefix == 0) return '0.0.0.0/0';
    final net =
        ipv4Bits(p.address) & (~((1 << (32 - p.prefix)) - 1) & 0xFFFFFFFF);
    final out = Uint8List(4)..buffer.asByteData().setUint32(0, net);
    return '${InternetAddress.fromRawAddress(out).address}/${p.prefix}';
  }
  if (p.prefix == 0) return '::/0';
  final shift = 128 - p.prefix;
  var bits = (_ipv6Bits(p.address) >> shift) << shift;
  final out = Uint8List(16);
  for (var i = 15; i >= 0; i--) {
    out[i] = (bits & BigInt.from(0xFF)).toInt();
    bits >>= 8;
  }
  return '${InternetAddress.fromRawAddress(out).address}/${p.prefix}';
}

/// Host-bit-free unicast subnet within `fc00::/7` or `2000::/3`, prefix <= 126.
bool isValidDhcpIpv6Cidr(String value) {
  final prefix = ipv6NetworkPrefix(value);
  if (prefix == null || prefix > 126) return false;
  final raw = InternetAddress.tryParse(value.split('/').first)?.rawAddress;
  if (raw == null || raw.length != 16) return false;
  return (prefix >= 7 && (raw[0] & 0xFE) == 0xFC) ||
      (prefix >= 3 && (raw[0] & 0xE0) == 0x20);
}
