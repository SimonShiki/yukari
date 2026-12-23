import 'dart:io';
import 'dart:typed_data';

import '../diagnostics/validation_rules.dart';
import '../models/models.dart';

/// Encodes an IPv4 CIDR string as protobuf `common.Ipv4Inet` JSON.
Map<String, Object?>? encodeIpv4Inet(String cidr) {
  final parts = cidr.trim().split('/');
  if (parts.length != 2) return null;
  final address = InternetAddress.tryParse(parts[0]);
  final prefix = parseDecimalInt(parts[1]);
  if (address?.type != InternetAddressType.IPv4 ||
      prefix == null ||
      prefix < 0 ||
      prefix > 32) {
    return null;
  }
  return {
    'address': {'addr': ByteData.sublistView(address!.rawAddress).getUint32(0)},
    'network_length': prefix,
  };
}

/// Encodes an IPv4 or IPv6 literal as protobuf `common.IpAddr` JSON.
Map<String, Object?>? encodeIpAddr(String raw) {
  final address = InternetAddress.tryParse(raw.trim());
  if (address == null) return null;
  final bytes = ByteData.sublistView(address.rawAddress);
  if (address.type == InternetAddressType.IPv4) {
    return {
      'ipv4': {'addr': bytes.getUint32(0)},
    };
  }
  return {
    'ipv6': {
      'part1': bytes.getUint32(0),
      'part2': bytes.getUint32(4),
      'part3': bytes.getUint32(8),
      'part4': bytes.getUint32(12),
    },
  };
}

/// Encodes an `ip:port` or `[ipv6]:port` string as protobuf `common.SocketAddr`.
Map<String, Object?>? encodeSocketAddr(String raw) {
  final trimmed = raw.trim();
  if (!isValidSocketAddress(trimmed)) return null;
  final match = RegExp(r'^\[([^\]]+)\]:(\d+)$|^([^:\[\]]+):(\d+)$')
      .firstMatch(trimmed);
  if (match == null) return null;
  final ip = encodeIpAddr(match[1] ?? match[3]!);
  final port = parseDecimalInt(match[2] ?? match[4]!);
  if (ip == null || port == null) return null;
  return {...ip, 'port': port};
}

/// Encodes a [PortForward] as protobuf `common.PortForwardConfigPb` JSON.
Map<String, Object?>? encodePortForwardPb(PortForward forward) {
  final socketType = switch (forward.protocol.trim().toUpperCase()) {
    'TCP' => 'TCP',
    'UDP' => 'UDP',
    _ => null,
  };
  final bind = encodeSocketAddr(forward.bindAddress);
  final dst = encodeSocketAddr(forward.destinationAddress);
  if (socketType == null || bind == null || dst == null) return null;
  final comment = forward.comment;
  return {
    'bind_addr': bind,
    'dst_addr': dst,
    'socket_type': socketType,
    if (comment != null && comment.isNotEmpty) 'comment': comment,
  };
}

/// Encodes a [Network]'s Magic DNS config as `core_config.DnsConfigRaw` JSON.
Map<String, Object?> encodeDnsConfigRaw(Network network) => {
  'domain': network.effectiveDnsDomain,
  'zone': [
    for (final zone in network.dns?.zones ?? const <DnsZone>[])
      {
        'origin': zone.origin,
        if (zone.ttl != null) 'ttl': zone.ttl,
        'records': [
          for (final record in zone.records)
            {
              'name': record.name,
              'type': record.type.wireName,
              if (record.ttl != null) 'ttl': record.ttl,
              'value': record.value,
            },
        ],
      },
  ],
};

/// Encodes an [AclConfig] as `acl.Acl` protobuf JSON for `AclPatch.acl`.
Map<String, Object?> encodeAclConfig(AclConfig acl) => acl.toJson();

/// Encodes [credentials] as `api.manage.ManagedCredentialSet` JSON.
Map<String, Object?> encodeManagedCredentials(
  List<ManagedCredential> credentials,
) => {
  'entries': [
    for (final credential in credentials)
      {
        'credential_id': credential.id,
        'credential_secret': credential.secret,
        'groups': credential.groups,
        'allow_relay': credential.allowRelay,
        'allowed_proxy_cidrs': credential.allowedProxyCidrs,
        'expiry_unix': credential.expiryUnix,
        'reusable': credential.reusable,
      },
  ],
};

/// Emits minimal multiset `REMOVE` + `ADD` patch entries from [previous] to [next].
List<Map<String, Object?>> diffPatchItems<T, K>({
  required List<T> previous,
  required List<T> next,
  required K Function(T item) keyOf,
  required Map<String, Object?> Function(String action, T item) build,
}) {
  final prevCounts = <K, int>{};
  final nextCounts = <K, int>{};
  for (final item in previous) {
    final key = keyOf(item);
    prevCounts[key] = (prevCounts[key] ?? 0) + 1;
  }
  for (final item in next) {
    final key = keyOf(item);
    nextCounts[key] = (nextCounts[key] ?? 0) + 1;
  }

  final ops = <Map<String, Object?>>[];
  final emittedRemoves = <K, int>{};
  for (final item in previous) {
    final key = keyOf(item);
    final excess = (prevCounts[key] ?? 0) - (nextCounts[key] ?? 0);
    final done = emittedRemoves[key] ?? 0;
    if (done < excess) {
      ops.add(build('REMOVE', item));
      emittedRemoves[key] = done + 1;
    }
  }
  final emittedAdds = <K, int>{};
  for (final item in next) {
    final key = keyOf(item);
    final excess = (nextCounts[key] ?? 0) - (prevCounts[key] ?? 0);
    final done = emittedAdds[key] ?? 0;
    if (done < excess) {
      ops.add(build('ADD', item));
      emittedAdds[key] = done + 1;
    }
  }
  return ops;
}
