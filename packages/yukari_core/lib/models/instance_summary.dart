import 'instance.dart';

/// Lightweight status entry returned by `listInstances()` without aggregating
/// peer, route, or event snapshots.
final class InstanceSummary {
  const InstanceSummary({
    required this.name,
    required this.state,
    this.latestError,
  });

  factory InstanceSummary.fromJson(Map<String, Object?> json) {
    final name = json['name'];
    if (name is! String) {
      throw const FormatException('InstanceSummary "name" must be a string');
    }
    final rawState = json['state'];
    if (rawState is! String) {
      throw const FormatException('InstanceSummary "state" must be a string');
    }
    final rawError = json['latest_error'];
    if (rawError != null && rawError is! String) {
      throw const FormatException(
        'InstanceSummary "latest_error" must be a string or null',
      );
    }
    final latestError = rawError is String && rawError.isNotEmpty
        ? rawError
        : null;
    final state = switch (rawState) {
      'created' || 'starting' => InstanceStatus.starting,
      'running' => InstanceStatus.running,
      'stopping' => InstanceStatus.stopping,
      'failed' => InstanceStatus.failed,
      'stopped' =>
        latestError != null ? InstanceStatus.failed : InstanceStatus.stopped,
      _ => InstanceStatus.unknown,
    };
    return InstanceSummary(name: name, state: state, latestError: latestError);
  }

  /// Instance identifier (saved network id in Yukari).
  final String name;

  /// Current lifecycle state reported by EasyTier.
  final InstanceStatus state;

  /// Latest error message reported by EasyTier, or null when absent/empty.
  final String? latestError;

  Map<String, Object?> toJson() => {
    'name': name,
    'state': state.name,
    'latest_error': latestError,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is InstanceSummary &&
          other.name == name &&
          other.state == state &&
          other.latestError == latestError);

  @override
  int get hashCode => Object.hash(name, state, latestError);

  @override
  String toString() =>
      'InstanceSummary(name: $name, state: $state, latestError: $latestError)';
}
