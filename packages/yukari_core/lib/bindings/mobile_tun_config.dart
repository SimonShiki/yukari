/// Member rejection reported by EasyTier's mobile TUN coordinator.
final class MobileTunMemberError {
  const MobileTunMemberError({
    required this.instanceName,
    required this.error,
  });

  factory MobileTunMemberError.fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw const FormatException('MobileTunMemberError must be a JSON object');
    }
    final instanceName = json['instance_name'];
    final error = json['error'];
    if (instanceName is! String || error is! String) {
      throw const FormatException(
        'MobileTunMemberError requires string instance_name and error',
      );
    }
    return MobileTunMemberError(instanceName: instanceName, error: error);
  }

  final String instanceName;
  final String error;

  @override
  bool operator ==(Object other) =>
      other is MobileTunMemberError &&
      other.instanceName == instanceName &&
      other.error == error;

  @override
  int get hashCode => Object.hash(instanceName, error);

  @override
  String toString() => 'MobileTunMemberError($instanceName: $error)';
}

/// Aggregated mobile TUN interface configuration returned by EasyTier.
final class MobileTunConfig {
  const MobileTunConfig({
    this.instanceNames = const [],
    this.addresses = const [],
    this.routes = const [],
    this.dns,
    this.rejected = const [],
  });

  factory MobileTunConfig.fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw const FormatException('MobileTunConfig must be a JSON object');
    }
    final dns = json['dns'];
    if (dns != null && dns is! String) {
      throw const FormatException('MobileTunConfig.dns must be a string');
    }
    return MobileTunConfig(
      instanceNames: _stringList(json['instance_names'], 'instance_names'),
      addresses: _stringList(json['addresses'], 'addresses'),
      routes: _stringList(json['routes'], 'routes'),
      dns: dns as String?,
      rejected: _rejectedList(json['rejected']),
    );
  }

  final List<String> instanceNames;
  final List<String> addresses;
  final List<String> routes;
  final String? dns;
  final List<MobileTunMemberError> rejected;

  /// Returns the rejection error for [instanceName], if EasyTier rejected it.
  String? rejectedErrorFor(String instanceName) {
    for (final entry in rejected) {
      if (entry.instanceName == instanceName) return entry.error;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is MobileTunConfig &&
      dns == other.dns &&
      _listEquals(instanceNames, other.instanceNames) &&
      _listEquals(addresses, other.addresses) &&
      _listEquals(routes, other.routes) &&
      _listEquals(rejected, other.rejected);

  @override
  int get hashCode => Object.hash(
    dns,
    Object.hashAll(instanceNames),
    Object.hashAll(addresses),
    Object.hashAll(routes),
    Object.hashAll(rejected),
  );
}

List<String> _stringList(Object? value, String field) {
  if (value is! List<Object?>) {
    throw FormatException('MobileTunConfig.$field must be a JSON array');
  }
  return List<String>.unmodifiable([
    for (final item in value)
      if (item is String)
        item
      else
        throw FormatException('MobileTunConfig.$field entries must be strings'),
  ]);
}

List<MobileTunMemberError> _rejectedList(Object? value) {
  if (value is! List<Object?>) {
    throw const FormatException('MobileTunConfig.rejected must be a JSON array');
  }
  return List<MobileTunMemberError>.unmodifiable([
    for (final item in value) MobileTunMemberError.fromJson(item),
  ]);
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
