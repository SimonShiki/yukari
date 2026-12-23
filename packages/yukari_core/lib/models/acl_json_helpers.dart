part of 'acl.dart';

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
