part of 'acl.dart';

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
