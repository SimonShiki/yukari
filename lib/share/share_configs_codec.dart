part of 'share_configs.dart';

String _encryptionName(EncryptionAlgorithm algorithm) => switch (algorithm) {
  EncryptionAlgorithm.xor => 'xor',
  EncryptionAlgorithm.aesGcm => 'aes-gcm',
  EncryptionAlgorithm.aes256Gcm => 'aes-256-gcm',
  EncryptionAlgorithm.chacha20 => 'chacha20',
};

String _compressionName(CompressionAlgorithm algorithm) => switch (algorithm) {
  CompressionAlgorithm.none => 'none',
  CompressionAlgorithm.zstd => 'zstd',
  CompressionAlgorithm.lzo => 'lzo',
};

Map<String, Object?> _configsToJson(SharedConfigs c) => {
  if (!c.dhcp) 'dhcp': false,
  if (c.dhcpIpv4Cidr != null) 'dhcpIpv4Cidr': c.dhcpIpv4Cidr,
  if (c.dhcpv6) 'dhcpv6': true,
  if (c.dhcpIpv6Cidr != null) 'dhcpIpv6Cidr': c.dhcpIpv6Cidr,
  if (!c.enableIpv6) 'enableIpv6': false,
  if (!c.enableEncryption) 'enableEncryption': false,
  if (c.encryptionAlgorithm != EncryptionAlgorithm.aesGcm)
    'encryptionAlgorithm': _encryptionName(c.encryptionAlgorithm),
  if (c.secureMode) 'secureMode': true,
  if (c.privateMode) 'privateMode': true,
  if (c.acceptDns) 'acceptDns': true,
  if (c.dnsZone != null) 'dnsZone': c.dnsZone,
  if (c.noTun) 'noTun': true,
  if (c.mtu != null) 'mtu': c.mtu,
  if (c.compressionAlgorithm != CompressionAlgorithm.none)
    'compressionAlgorithm': _compressionName(c.compressionAlgorithm),
  if (c.defaultProtocol != NodeProtocol.tcp)
    'defaultProtocol': c.defaultProtocol.name,
  if (c.latencyFirst) 'latencyFirst': true,
  if (c.useSmoltcp) 'useSmoltcp': true,
  if (c.enableKcpProxy) 'enableKcpProxy': true,
  if (c.enableQuicProxy) 'enableQuicProxy': true,
  if (c.enableUdpFec) 'enableUdpFec': true,
  if (c.disableP2p) 'disableP2p': true,
  if (c.p2pOnly) 'p2pOnly': true,
  if (c.relayAllPeerRpc) 'relayAllPeerRpc': true,
  if (c.stunServers.isNotEmpty) 'stunServers': c.stunServers,
  if (c.tcpStunServers.isNotEmpty) 'tcpStunServers': c.tcpStunServers,
  if (c.stunServersV6.isNotEmpty) 'stunServersV6': c.stunServersV6,
};

/// Parses and validates [value] into a [SharedConfigs], or null if absent.
SharedConfigs? configsFromJson(Object? value) {
  if (value == null) return null;
  if (value is! Map<String, Object?>) {
    throw const FormatException('Share configs are not an object');
  }
  final noTun = _flag(value['noTun'], 'noTun');
  final acceptDns = _flag(value['acceptDns'], 'acceptDns');
  if (noTun && acceptDns) {
    throw const FormatException('Share configs run both without a TUN and DNS');
  }
  return SharedConfigs(
    dhcp: _flag(value['dhcp'], 'dhcp', fallback: true),
    dhcpIpv4Cidr: _cidr(value['dhcpIpv4Cidr'], 'dhcpIpv4Cidr', v6: false),
    dhcpv6: _flag(value['dhcpv6'], 'dhcpv6'),
    dhcpIpv6Cidr: _cidr(value['dhcpIpv6Cidr'], 'dhcpIpv6Cidr', v6: true),
    enableIpv6: _flag(value['enableIpv6'], 'enableIpv6', fallback: true),
    enableEncryption: _flag(
      value['enableEncryption'],
      'enableEncryption',
      fallback: true,
    ),
    encryptionAlgorithm: _encryption(value['encryptionAlgorithm']),
    secureMode: _flag(value['secureMode'], 'secureMode'),
    privateMode: _flag(value['privateMode'], 'privateMode'),
    acceptDns: acceptDns,
    dnsZone: _zone(value['dnsZone']),
    noTun: noTun,
    mtu: _mtu(value['mtu']),
    compressionAlgorithm: _compression(value['compressionAlgorithm']),
    defaultProtocol: _protocol(value['defaultProtocol']),
    latencyFirst: _flag(value['latencyFirst'], 'latencyFirst'),
    useSmoltcp: _flag(value['useSmoltcp'], 'useSmoltcp'),
    enableKcpProxy: _flag(value['enableKcpProxy'], 'enableKcpProxy'),
    enableQuicProxy: _flag(value['enableQuicProxy'], 'enableQuicProxy'),
    enableUdpFec: _flag(value['enableUdpFec'], 'enableUdpFec'),
    disableP2p: _flag(value['disableP2p'], 'disableP2p'),
    p2pOnly: _flag(value['p2pOnly'], 'p2pOnly'),
    relayAllPeerRpc: _flag(value['relayAllPeerRpc'], 'relayAllPeerRpc'),
    stunServers: _stunList(value['stunServers'], 'stunServers'),
    tcpStunServers: _stunList(value['tcpStunServers'], 'tcpStunServers'),
    stunServersV6: _stunList(value['stunServersV6'], 'stunServersV6'),
  );
}

String? _zoneToShare(String zone) {
  final text = zone.trim();
  if (isDefaultDnsDomain(text) || !_shareableZone(text)) return null;
  return text;
}

bool _shareableZone(String zone) =>
    isValidDnsZoneText(zone) && shareableHost(zone);

bool _flag(Object? value, String field, {bool fallback = false}) {
  if (value == null) return fallback;
  if (value is! bool) {
    throw FormatException('Share config $field is not a boolean');
  }
  return value;
}

String? _cidr(Object? value, String field, {required bool v6}) {
  if (value == null) return null;
  if (value is! String || value.trim().isEmpty || value != value.trim()) {
    throw FormatException('Share config $field is invalid');
  }
  final prefix = v6 ? ipv6NetworkPrefix(value) : ipv4NetworkPrefix(value);
  final maxPrefix = v6 ? 126 : 30;
  if (prefix == null || prefix > maxPrefix) {
    throw FormatException('Share config $field is invalid');
  }
  return value;
}

int? _mtu(Object? value) {
  if (value == null) return null;
  if (value is! int || value < 576 || value > 65535) {
    throw const FormatException('Share config mtu is out of range');
  }
  return value == _defaultMtu ? null : value;
}

EncryptionAlgorithm _encryption(Object? value) {
  if (value == null) return EncryptionAlgorithm.aesGcm;
  for (final algorithm in EncryptionAlgorithm.values) {
    if (_encryptionName(algorithm) == value) return algorithm;
  }
  throw FormatException('Share config encryptionAlgorithm is invalid: $value');
}

CompressionAlgorithm _compression(Object? value) {
  if (value == null) return CompressionAlgorithm.none;
  for (final algorithm in CompressionAlgorithm.values) {
    if (_compressionName(algorithm) == value) return algorithm;
  }
  throw FormatException('Share config compressionAlgorithm is invalid: $value');
}

NodeProtocol _protocol(Object? value) {
  if (value == null) return NodeProtocol.tcp;
  if (value is String) {
    if (NodeProtocol.values.asNameMap()[value] case final p?) return p;
  }
  throw FormatException('Share config defaultProtocol is invalid: $value');
}

String? _zone(Object? value) {
  if (value == null) return null;
  if (value is! String || value != value.trim() || !_shareableZone(value)) {
    throw const FormatException('Share config DNS zone is invalid');
  }
  return value;
}

List<String> _stunList(Object? value, String field) {
  if (value == null) return const [];
  if (value is! List<Object?> || value.length > _maxStunServersPerList) {
    throw FormatException('Share config $field is invalid');
  }
  return [
    for (final entry in value)
      if (entry is String &&
          entry == entry.trim() &&
          entry.isNotEmpty &&
          isValidStunServer(entry))
        entry
      else
        throw FormatException('Share config $field contains an invalid server'),
  ];
}
