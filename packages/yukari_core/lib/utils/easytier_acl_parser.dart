import '../models/acl.dart';
import 'toml_table_reader.dart';

/// Parses an EasyTier TOML `[acl]` table into a strongly-typed [AclConfig].
AclConfig parseEasyTierAcl(Map<dynamic, dynamic> source) {
  final root = TomlTrackingMap(source);
  final rawV1 = root['acl_v1'];
  if (root.unread.isNotEmpty) {
    throw FormatException(
      'Unknown acl keys: ${root.unread.keys.join(', ')}',
    );
  }
  if (rawV1 == null) return AclConfig();

  final v1 = TomlTrackingMap(reqMap(rawV1, 'acl.acl_v1'));
  final rawChains = optList(v1['chains'], 'acl.acl_v1.chains');
  final rawGroup = v1['group'];
  if (v1.unread.isNotEmpty) {
    throw FormatException(
      'Unknown acl.acl_v1 keys: ${v1.unread.keys.join(', ')}',
    );
  }

  return AclConfig(
    chains: [
      for (final item in rawChains ?? const <Object?>[])
        _parseChain(reqMap(item, 'acl.acl_v1.chains[]')),
    ],
    group: rawGroup == null
        ? null
        : _parseGroup(reqMap(rawGroup, 'acl.acl_v1.group')),
  );
}

AclGroupInfo _parseGroup(Map<dynamic, dynamic> source) {
  final data = TomlTrackingMap(source);
  final rawDeclares = optList(data['declares'], 'acl.acl_v1.group.declares');
  final members = optStringList(data['members'], 'acl.acl_v1.group.members');
  if (data.unread.isNotEmpty) {
    throw FormatException(
      'Unknown acl.acl_v1.group keys: ${data.unread.keys.join(', ')}',
    );
  }

  return AclGroupInfo(
    declares: [
      for (final item in rawDeclares ?? const <Object?>[])
        _parseGroupIdentity(reqMap(item, 'acl.acl_v1.group.declares[]')),
    ],
    members: members,
  );
}

AclGroupIdentity _parseGroupIdentity(Map<dynamic, dynamic> source) {
  final data = TomlTrackingMap(source);
  final name = reqString(
    data['group_name'],
    'acl.acl_v1.group.declares[].group_name',
  );
  final secret =
      optString(
        data['group_secret'],
        'acl.acl_v1.group.declares[].group_secret',
      ) ??
      '';
  if (data.unread.isNotEmpty) {
    throw FormatException(
      'Unknown acl.acl_v1.group.declares[] keys: ${data.unread.keys.join(', ')}',
    );
  }
  return AclGroupIdentity(groupName: name, groupSecret: secret);
}

AclChain _parseChain(Map<dynamic, dynamic> source) {
  final data = TomlTrackingMap(source);
  final name = optString(data['name'], 'acl.acl_v1.chains[].name') ?? '';
  final chainTypeRaw = data['chain_type'];
  final chainType = AclChainType.tryParse(chainTypeRaw);
  if (chainType == null) {
    throw FormatException(
      'Invalid acl.acl_v1.chains[].chain_type: $chainTypeRaw',
    );
  }
  final description =
      optString(data['description'], 'acl.acl_v1.chains[].description') ?? '';
  // Proto3 defaults omitted booleans to false in EasyTier.
  final enabled =
      optBool(data['enabled'], 'acl.acl_v1.chains[].enabled') ?? false;
  final defaultAction = optEnum(
    data['default_action'],
    'acl.acl_v1.chains[].default_action',
    AclAction.tryParse,
    AclAction.noop,
  );
  final rawRules = optList(data['rules'], 'acl.acl_v1.chains[].rules');
  if (data.unread.isNotEmpty) {
    throw FormatException(
      'Unknown acl.acl_v1.chains[] keys: ${data.unread.keys.join(', ')}',
    );
  }

  return AclChain(
    name: name,
    chainType: chainType,
    description: description,
    enabled: enabled,
    defaultAction: defaultAction,
    rules: [
      for (final item in rawRules ?? const <Object?>[])
        _parseRule(reqMap(item, 'acl.acl_v1.chains[].rules[]')),
    ],
  );
}

AclRule _parseRule(Map<dynamic, dynamic> source) {
  const prefix = 'acl.acl_v1.chains[].rules[]';
  final data = TomlTrackingMap(source);
  final rule = AclRule(
    name: optString(data['name'], '$prefix.name') ?? '',
    description: optString(data['description'], '$prefix.description') ?? '',
    priority: optInt(data['priority'], '$prefix.priority') ?? 0,
    // Proto3 defaults omitted booleans to false in EasyTier.
    enabled: optBool(data['enabled'], '$prefix.enabled') ?? false,
    protocol: optEnum(
      data['protocol'],
      '$prefix.protocol',
      AclProtocol.tryParse,
      AclProtocol.unspecified,
    ),
    ports: optStringList(data['ports'], '$prefix.ports'),
    sourceIps: optStringList(data['source_ips'], '$prefix.source_ips'),
    destinationIps: optStringList(
      data['destination_ips'],
      '$prefix.destination_ips',
    ),
    sourcePorts: optStringList(data['source_ports'], '$prefix.source_ports'),
    action: optEnum(
      data['action'],
      '$prefix.action',
      AclAction.tryParse,
      AclAction.noop,
    ),
    rateLimit: optInt(data['rate_limit'], '$prefix.rate_limit') ?? 0,
    burstLimit: optInt(data['burst_limit'], '$prefix.burst_limit') ?? 0,
    stateful: optBool(data['stateful'], '$prefix.stateful') ?? false,
    sourceGroups: optStringList(data['source_groups'], '$prefix.source_groups'),
    destinationGroups: optStringList(
      data['destination_groups'],
      '$prefix.destination_groups',
    ),
  );
  if (data.unread.isNotEmpty) {
    throw FormatException(
      'Unknown $prefix keys: ${data.unread.keys.join(', ')}',
    );
  }
  return rule;
}
