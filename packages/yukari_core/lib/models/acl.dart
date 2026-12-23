import 'acl_enums.dart';

export 'acl_enums.dart';

/// Declaration of an ACL group name and its shared secret.
final class AclGroupIdentity {
  AclGroupIdentity({required this.groupName, this.groupSecret = ''});

  String groupName;
  String groupSecret;

  AclGroupIdentity copyWith({String? groupName, String? groupSecret}) =>
      AclGroupIdentity(
        groupName: groupName ?? this.groupName,
        groupSecret: groupSecret ?? this.groupSecret,
      );

  AclGroupIdentity copy() => copyWith();

  factory AclGroupIdentity.fromJson(Map<String, Object?> json) =>
      AclGroupIdentity(
        groupName: _reqString(
          _pick(json, 'group_name', 'groupName'),
          'group_name',
        ),
        groupSecret:
            _optString(
              _pick(json, 'group_secret', 'groupSecret'),
              'group_secret',
            ) ??
            '',
      );

  Map<String, Object?> toJson({bool includeSecrets = true}) => {
    'group_name': groupName,
    if (includeSecrets) 'group_secret': groupSecret,
  };
}

/// Group declarations and local group memberships for an EasyTier ACL.
final class AclGroupInfo {
  AclGroupInfo({
    List<AclGroupIdentity> declares = const [],
    List<String> members = const [],
  }) : declares = [for (final item in declares) item.copy()],
       members = List<String>.from(members);

  List<AclGroupIdentity> declares;
  List<String> members;

  AclGroupInfo copyWith({
    List<AclGroupIdentity>? declares,
    List<String>? members,
  }) => AclGroupInfo(
    declares: declares ?? this.declares,
    members: members ?? this.members,
  );

  AclGroupInfo copy() => copyWith();

  factory AclGroupInfo.fromJson(Map<String, Object?> json) {
    final rawDeclares = _optList(json['declares'], 'declares');
    return AclGroupInfo(
      declares: [
        for (final item in rawDeclares ?? const <Object?>[])
          AclGroupIdentity.fromJson(_reqMap(item, 'declares[]')),
      ],
      members: _optStringList(json['members'], 'members'),
    );
  }

  Map<String, Object?> toJson({bool includeSecrets = true}) => {
    'declares': [
      for (final item in declares) item.toJson(includeSecrets: includeSecrets),
    ],
    'members': List<String>.from(members),
  };
}

/// A single EasyTier ACL rule. Rate and burst limits are expressed in PPS / packets.
final class AclRule {
  AclRule({
    this.name = '',
    this.description = '',
    this.priority = 0,
    this.enabled = true,
    this.protocol = AclProtocol.unspecified,
    List<String> ports = const [],
    List<String> sourceIps = const [],
    List<String> destinationIps = const [],
    List<String> sourcePorts = const [],
    this.action = AclAction.noop,
    this.rateLimit = 0,
    this.burstLimit = 0,
    this.stateful = false,
    List<String> sourceGroups = const [],
    List<String> destinationGroups = const [],
  }) : ports = List<String>.from(ports),
       sourceIps = List<String>.from(sourceIps),
       destinationIps = List<String>.from(destinationIps),
       sourcePorts = List<String>.from(sourcePorts),
       sourceGroups = List<String>.from(sourceGroups),
       destinationGroups = List<String>.from(destinationGroups);

  String name;
  String description;
  int priority;
  bool enabled;
  AclProtocol protocol;
  List<String> ports;
  List<String> sourceIps;
  List<String> destinationIps;
  List<String> sourcePorts;
  AclAction action;
  int rateLimit;
  int burstLimit;
  bool stateful;
  List<String> sourceGroups;
  List<String> destinationGroups;

  AclRule copyWith({
    String? name,
    String? description,
    int? priority,
    bool? enabled,
    AclProtocol? protocol,
    List<String>? ports,
    List<String>? sourceIps,
    List<String>? destinationIps,
    List<String>? sourcePorts,
    AclAction? action,
    int? rateLimit,
    int? burstLimit,
    bool? stateful,
    List<String>? sourceGroups,
    List<String>? destinationGroups,
  }) => AclRule(
    name: name ?? this.name,
    description: description ?? this.description,
    priority: priority ?? this.priority,
    enabled: enabled ?? this.enabled,
    protocol: protocol ?? this.protocol,
    ports: ports ?? this.ports,
    sourceIps: sourceIps ?? this.sourceIps,
    destinationIps: destinationIps ?? this.destinationIps,
    sourcePorts: sourcePorts ?? this.sourcePorts,
    action: action ?? this.action,
    rateLimit: rateLimit ?? this.rateLimit,
    burstLimit: burstLimit ?? this.burstLimit,
    stateful: stateful ?? this.stateful,
    sourceGroups: sourceGroups ?? this.sourceGroups,
    destinationGroups: destinationGroups ?? this.destinationGroups,
  );

  AclRule copy() => copyWith();

  factory AclRule.fromJson(Map<String, Object?> json) => AclRule(
    name: _optString(json['name'], 'name') ?? '',
    description: _optString(json['description'], 'description') ?? '',
    priority: _optInt(json['priority'], 'priority') ?? 0,
    // Proto3 omits false booleans; EasyTier treats omitted enabled as false.
    enabled: _optBool(json['enabled'], 'enabled') ?? false,
    protocol: _optEnum(
      json['protocol'],
      'protocol',
      AclProtocol.tryParse,
      AclProtocol.unspecified,
    ),
    ports: _optStringList(json['ports'], 'ports'),
    sourceIps: _optStringList(
      _pick(json, 'source_ips', 'sourceIps'),
      'source_ips',
    ),
    destinationIps: _optStringList(
      _pick(json, 'destination_ips', 'destinationIps'),
      'destination_ips',
    ),
    sourcePorts: _optStringList(
      _pick(json, 'source_ports', 'sourcePorts'),
      'source_ports',
    ),
    action: _optEnum(json['action'], 'action', AclAction.tryParse, AclAction.noop),
    rateLimit: _optInt(_pick(json, 'rate_limit', 'rateLimit'), 'rate_limit') ?? 0,
    burstLimit:
        _optInt(_pick(json, 'burst_limit', 'burstLimit'), 'burst_limit') ?? 0,
    stateful: _optBool(json['stateful'], 'stateful') ?? false,
    sourceGroups: _optStringList(
      _pick(json, 'source_groups', 'sourceGroups'),
      'source_groups',
    ),
    destinationGroups: _optStringList(
      _pick(json, 'destination_groups', 'destinationGroups'),
      'destination_groups',
    ),
  );

  Map<String, Object?> toJson() => {
    'name': name,
    if (description.isNotEmpty) 'description': description,
    'priority': priority,
    'enabled': enabled,
    'protocol': protocol.wireName,
    if (ports.isNotEmpty) 'ports': List<String>.from(ports),
    if (sourceIps.isNotEmpty) 'source_ips': List<String>.from(sourceIps),
    if (destinationIps.isNotEmpty)
      'destination_ips': List<String>.from(destinationIps),
    if (sourcePorts.isNotEmpty) 'source_ports': List<String>.from(sourcePorts),
    'action': action.wireName,
    if (rateLimit != 0) 'rate_limit': rateLimit,
    if (burstLimit != 0) 'burst_limit': burstLimit,
    'stateful': stateful,
    if (sourceGroups.isNotEmpty)
      'source_groups': List<String>.from(sourceGroups),
    if (destinationGroups.isNotEmpty)
      'destination_groups': List<String>.from(destinationGroups),
  };
}

/// Ordered list of [AclRule]s evaluated for one chain direction.
final class AclChain {
  AclChain({
    required this.name,
    required this.chainType,
    this.description = '',
    this.enabled = true,
    this.defaultAction = AclAction.noop,
    List<AclRule> rules = const [],
  }) : rules = [for (final rule in rules) rule.copy()];

  String name;
  AclChainType chainType;
  String description;
  bool enabled;
  AclAction defaultAction;
  List<AclRule> rules;

  AclChain copyWith({
    String? name,
    AclChainType? chainType,
    String? description,
    bool? enabled,
    AclAction? defaultAction,
    List<AclRule>? rules,
  }) => AclChain(
    name: name ?? this.name,
    chainType: chainType ?? this.chainType,
    description: description ?? this.description,
    enabled: enabled ?? this.enabled,
    defaultAction: defaultAction ?? this.defaultAction,
    rules: rules ?? this.rules,
  );

  AclChain copy() => copyWith();

  factory AclChain.fromJson(Map<String, Object?> json) {
    final rawRules = _optList(json['rules'], 'rules');
    return AclChain(
      name: _optString(json['name'], 'name') ?? '',
      chainType: _optEnum(
        _pick(json, 'chain_type', 'chainType'),
        'chain_type',
        AclChainType.tryParse,
        AclChainType.inbound,
      ),
      description: _optString(json['description'], 'description') ?? '',
      // Proto3 omits false booleans; EasyTier treats omitted enabled as false.
      enabled: _optBool(json['enabled'], 'enabled') ?? false,
      defaultAction: _optEnum(
        _pick(json, 'default_action', 'defaultAction'),
        'default_action',
        AclAction.tryParse,
        AclAction.noop,
      ),
      rules: [
        for (final item in rawRules ?? const <Object?>[])
          AclRule.fromJson(_reqMap(item, 'rules[]')),
      ],
    );
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'chain_type': chainType.wireName,
    if (description.isNotEmpty) 'description': description,
    'enabled': enabled,
    'default_action': defaultAction.wireName,
    'rules': [for (final rule in rules) rule.toJson()],
  };
}

/// Top-level EasyTier 2.7 `acl.Acl` (`acl_v1`) configuration.
final class AclConfig {
  AclConfig({List<AclChain> chains = const [], AclGroupInfo? group})
    : chains = [for (final chain in chains) chain.copy()],
      group = group?.copy();

  List<AclChain> chains;
  AclGroupInfo? group;

  AclConfig copyWith({
    List<AclChain>? chains,
    AclGroupInfo? group,
    bool clearGroup = false,
  }) => AclConfig(
    chains: chains ?? this.chains,
    group: clearGroup ? null : (group ?? this.group),
  );

  AclConfig copy() => AclConfig(chains: chains, group: group?.copy());

  factory AclConfig.fromJson(Map<String, Object?> json) {
    if (json.isEmpty) return AclConfig();
    final hasWrapper = json.containsKey('acl_v1') || json.containsKey('aclV1');
    final Map<String, Object?> v1;
    if (hasWrapper) {
      final raw = _pick(json, 'acl_v1', 'aclV1');
      if (raw == null) return AclConfig();
      v1 = _reqMap(raw, 'acl_v1');
    } else {
      v1 = json;
    }
    final rawChains = _optList(v1['chains'], 'chains');
    final rawGroup = v1['group'];
    return AclConfig(
      chains: [
        for (final item in rawChains ?? const <Object?>[])
          AclChain.fromJson(_reqMap(item, 'chains[]')),
      ],
      group: rawGroup == null
          ? null
          : AclGroupInfo.fromJson(_reqMap(rawGroup, 'group')),
    );
  }

  Map<String, Object?> toJson({bool includeSecrets = true}) => {
    'acl_v1': {
      'chains': [for (final chain in chains) chain.toJson()],
      if (group != null) 'group': group!.toJson(includeSecrets: includeSecrets),
    },
  };
}

Object? _pick(Map<String, Object?> json, String snake, String camel) =>
    json.containsKey(snake) ? json[snake] : json[camel];

Map<String, Object?> _reqMap(Object? value, String field) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) return Map<String, Object?>.from(value);
  throw FormatException('$field must be an object');
}

List<Object?>? _optList(Object? value, String field) {
  if (value == null) return null;
  if (value is List) return value;
  throw FormatException('$field must be a list');
}

String _reqString(Object? value, String field) => value is String
    ? value
    : throw FormatException('$field must be a string');

String? _optString(Object? value, String field) {
  if (value == null) return null;
  return value is String
      ? value
      : throw FormatException('$field must be a string');
}

int? _optInt(Object? value, String field) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is String) {
    final parsed = int.tryParse(value);
    if (parsed != null) return parsed;
  }
  throw FormatException('$field must be an integer');
}

bool? _optBool(Object? value, String field) {
  if (value == null) return null;
  return value is bool
      ? value
      : throw FormatException('$field must be a boolean');
}

List<String> _optStringList(Object? value, String field) {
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
  if (parsed == null) {
    throw FormatException('Invalid $field value: $value');
  }
  return parsed;
}
