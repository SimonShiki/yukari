import 'dart:collection';

/// Tracks which fields a typed TOML parser consumed so unread keys can be
/// surfaced as extensions or rejected.
final class TomlTrackingMap extends MapBase<dynamic, dynamic> {
  TomlTrackingMap(this._source);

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

Map<dynamic, dynamic> reqMap(Object? value, String field) =>
    value is Map ? value : throw FormatException('$field must be a table');

Map<String, Object?> reqStringMap(Object? value, String field) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) return Map<String, Object?>.from(value);
  throw FormatException('$field must be an object');
}

Map<dynamic, dynamic>? optMap(Object? value, String field) =>
    value == null ? null : reqMap(value, field);

List<dynamic>? optList(Object? value, String field) => value == null
    ? null
    : (value is List ? value : throw FormatException('$field must be a list'));

String reqString(Object? value, String field) =>
    value is String ? value : throw FormatException('$field must be a string');

String? optString(Object? value, String field) => value == null
    ? null
    : (value is String
          ? value
          : throw FormatException('$field must be a string'));

bool? optBool(Object? value, String field) => value == null
    ? null
    : (value is bool
          ? value
          : throw FormatException('$field must be a boolean'));

final _unsignedDecimalPattern = RegExp(r'^\d+$');

int? optInt(Object? value, String field, {bool allowStringInt = false}) {
  if (value == null) return null;
  if (value is int) return value;
  if (allowStringInt &&
      value is String &&
      _unsignedDecimalPattern.hasMatch(value)) {
    final parsed = int.tryParse(value);
    if (parsed != null) return parsed;
  }
  throw FormatException('$field must be an integer');
}

int reqInt(Object? value, String field) =>
    value is int ? value : throw FormatException('$field must be an integer');

List<String> stringList(List<dynamic> values, String field) => [
  for (final item in values) reqString(item, '$field[]'),
];

List<String> optStringList(Object? value, String field) {
  final list = optList(value, field);
  if (list == null) return [];
  return stringList(list, field);
}

T optEnum<T>(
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
