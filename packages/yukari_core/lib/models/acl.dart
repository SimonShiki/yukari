import '../utils/toml_table_reader.dart';
import 'acl_enums.dart';

export 'acl_enums.dart';

part 'acl_group.dart';
part 'acl_rule.dart';

Object? _pick(Map<String, Object?> json, String snake, String camel) =>
    json.containsKey(snake) ? json[snake] : json[camel];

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
    final rawRules = optList(json['rules'], 'rules');
    return AclChain(
      name: optString(json['name'], 'name') ?? '',
      chainType: optEnum(
        _pick(json, 'chain_type', 'chainType'),
        'chain_type',
        AclChainType.tryParse,
        AclChainType.inbound,
      ),
      description: optString(json['description'], 'description') ?? '',
      // Proto3 omits false booleans; EasyTier treats omitted enabled as false.
      enabled: optBool(json['enabled'], 'enabled') ?? false,
      defaultAction: optEnum(
        _pick(json, 'default_action', 'defaultAction'),
        'default_action',
        AclAction.tryParse,
        AclAction.noop,
      ),
      rules: [
        for (final item in rawRules ?? const <Object?>[])
          AclRule.fromJson(reqStringMap(item, 'rules[]')),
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
      v1 = reqStringMap(raw, 'acl_v1');
    } else {
      v1 = json;
    }
    final rawChains = optList(v1['chains'], 'chains');
    final rawGroup = v1['group'];
    return AclConfig(
      chains: [
        for (final item in rawChains ?? const <Object?>[])
          AclChain.fromJson(reqStringMap(item, 'chains[]')),
      ],
      group: rawGroup == null
          ? null
          : AclGroupInfo.fromJson(reqStringMap(rawGroup, 'group')),
    );
  }

  Map<String, Object?> toJson({bool includeSecrets = true}) => {
    'acl_v1': {
      'chains': [for (final chain in chains) chain.toJson()],
      if (group != null) 'group': group!.toJson(includeSecrets: includeSecrets),
    },
  };
}
