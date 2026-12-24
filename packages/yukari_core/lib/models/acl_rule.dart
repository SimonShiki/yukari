part of 'acl.dart';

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
    action: _optEnum(
      json['action'],
      'action',
      AclAction.tryParse,
      AclAction.noop,
    ),
    rateLimit:
        _optInt(_pick(json, 'rate_limit', 'rateLimit'), 'rate_limit') ?? 0,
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
