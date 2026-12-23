import 'dart:collection';

import '../models/acl.dart';

/// Parses an EasyTier TOML `[acl]` table into a strongly-typed [AclConfig].
AclConfig parseEasyTierAcl(Map<dynamic, dynamic> source) {
  final root = _AclTrackingMap(source);
  final rawV1 = root['acl_v1'];
  if (root.unread.isNotEmpty) {
    throw FormatException(
      'Unknown acl keys: ${root.unread.keys.join(', ')}',
    );
  }
  if (rawV1 == null) return AclConfig();

  final v1 = _AclTrackingMap(_reqMap(rawV1, 'acl.acl_v1'));
  final rawChains = _optList(v1['chains'], 'acl.acl_v1.chains');
  final rawGroup = v1['group'];
  if (v1.unread.isNotEmpty) {
    throw FormatException(
      'Unknown acl.acl_v1 keys: ${v1.unread.keys.join(', ')}',
    );
  }

  return AclConfig(
    chains: [
      for (final item in rawChains ?? const <Object?>[])
        _parseChain(_reqMap(item, 'acl.acl_v1.chains[]')),
    ],
    group: rawGroup == null
        ? null
        : _parseGroup(_reqMap(rawGroup, 'acl.acl_v1.group')),
  );
}

AclGroupInfo _parseGroup(Map<dynamic, dynamic> source) {
  final data = _AclTrackingMap(source);
  final rawDeclares = _optList(data['declares'], 'acl.acl_v1.group.declares');
  final members = _stringList(data['members'], 'acl.acl_v1.group.members');
  if (data.unread.isNotEmpty) {
    throw FormatException(
      'Unknown acl.acl_v1.group keys: ${data.unread.keys.join(', ')}',
    );
  }

  return AclGroupInfo(
    declares: [
      for (final item in rawDeclares ?? const <Object?>[])
        _parseGroupIdentity(_reqMap(item, 'acl.acl_v1.group.declares[]')),
    ],
    members: members,
  );
}

AclGroupIdentity _parseGroupIdentity(Map<dynamic, dynamic> source) {
  final data = _AclTrackingMap(source);
  final name = _reqString(
    data['group_name'],
    'acl.acl_v1.group.declares[].group_name',
  );
  final secret =
      _optString(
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
  final data = _AclTrackingMap(source);
  final name = _optString(data['name'], 'acl.acl_v1.chains[].name') ?? '';
  final chainTypeRaw = data['chain_type'];
  final chainType = AclChainType.tryParse(chainTypeRaw);
  if (chainType == null) {
    throw FormatException(
      'Invalid acl.acl_v1.chains[].chain_type: $chainTypeRaw',
    );
  }
  final description =
      _optString(data['description'], 'acl.acl_v1.chains[].description') ?? '';
  // Proto3 defaults omitted booleans to false in EasyTier.
  final enabled =
      _optBool(data['enabled'], 'acl.acl_v1.chains[].enabled') ?? false;
  final defaultAction = _optEnum(
    data['default_action'],
    'acl.acl_v1.chains[].default_action',
    AclAction.tryParse,
    AclAction.noop,
  );
  final rawRules = _optList(data['rules'], 'acl.acl_v1.chains[].rules');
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
        _parseRule(_reqMap(item, 'acl.acl_v1.chains[].rules[]')),
    ],
  );
}

AclRule _parseRule(Map<dynamic, dynamic> source) {
  const prefix = 'acl.acl_v1.chains[].rules[]';
  final data = _AclTrackingMap(source);
  final rule = AclRule(
    name: _optString(data['name'], '$prefix.name') ?? '',
    description: _optString(data['description'], '$prefix.description') ?? '',
    priority: _optInt(data['priority'], '$prefix.priority') ?? 0,
    // Proto3 defaults omitted booleans to false in EasyTier.
    enabled: _optBool(data['enabled'], '$prefix.enabled') ?? false,
    protocol: _optEnum(
      data['protocol'],
      '$prefix.protocol',
      AclProtocol.tryParse,
      AclProtocol.unspecified,
    ),
    ports: _stringList(data['ports'], '$prefix.ports'),
    sourceIps: _stringList(data['source_ips'], '$prefix.source_ips'),
    destinationIps: _stringList(
      data['destination_ips'],
      '$prefix.destination_ips',
    ),
    sourcePorts: _stringList(data['source_ports'], '$prefix.source_ports'),
    action: _optEnum(
      data['action'],
      '$prefix.action',
      AclAction.tryParse,
      AclAction.noop,
    ),
    rateLimit: _optInt(data['rate_limit'], '$prefix.rate_limit') ?? 0,
    burstLimit: _optInt(data['burst_limit'], '$prefix.burst_limit') ?? 0,
    stateful: _optBool(data['stateful'], '$prefix.stateful') ?? false,
    sourceGroups: _stringList(data['source_groups'], '$prefix.source_groups'),
    destinationGroups: _stringList(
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

final class _AclTrackingMap extends MapBase<dynamic, dynamic> {
  _AclTrackingMap(this._source);

  final Map<dynamic, dynamic> _source;
  final _read = <Object?>{};

  Map<String, Object?> get unread => {
    for (final MapEntry(:key, :value) in _source.entries)
      if (!_read.contains(key)) key.toString(): value as Object?,
  };

  @override
  Iterable<dynamic> get keys => _source.keys;

  @override
  dynamic operator [](Object? key) {
    _read.add(key);
    return _source[key];
  }

  @override
  void operator []=(dynamic key, dynamic value) => _source[key] = value;

  @override
  void clear() => _source.clear();

  @override
  dynamic remove(Object? key) => _source.remove(key);
}

Map<dynamic, dynamic> _reqMap(Object? value, String field) => value is Map
    ? value
    : throw FormatException('$field must be a table');

List<dynamic>? _optList(Object? value, String field) => value == null
    ? null
    : (value is List ? value : throw FormatException('$field must be a list'));

String _reqString(Object? value, String field) => value is String
    ? value
    : throw FormatException('$field must be a string');

String? _optString(Object? value, String field) => value == null
    ? null
    : (value is String
          ? value
          : throw FormatException('$field must be a string'));

bool? _optBool(Object? value, String field) => value == null
    ? null
    : (value is bool
          ? value
          : throw FormatException('$field must be a boolean'));

int? _optInt(Object? value, String field) => value == null
    ? null
    : (value is int ? value : throw FormatException('$field must be an integer'));

List<String> _stringList(Object? value, String field) {
  final list = _optList(value, field);
  if (list == null) return [];
  return [for (final item in list) _reqString(item, '$field[]')];
}

T _optEnum<T>(
  Object? value,
  String field,
  T? Function(Object?) parser,
  T fallback,
) {
  if (value == null) return fallback;
  final parsed = parser(value);
  if (parsed == null) throw FormatException('Invalid $field: $value');
  return parsed;
}
