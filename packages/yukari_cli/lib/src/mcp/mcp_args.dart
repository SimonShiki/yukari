import '../errors.dart';

String requireString(Object? value, String field) {
  if (value is! String) {
    throw ConfigInputException('$field must be a string.');
  }
  return value;
}

String requireNonEmptyString(Object? value, String field) {
  final text = requireString(value, field).trim();
  if (text.isEmpty) {
    throw ConfigInputException('$field cannot be empty.');
  }
  return text;
}

String? optionalString(Object? value, String field) {
  if (value == null) return null;
  if (value is! String) {
    throw ConfigInputException('$field must be a string.');
  }
  return value;
}

bool optionalBool(Object? value, String field, {required bool defaultValue}) {
  if (value == null) return defaultValue;
  if (value is! bool) {
    throw ConfigInputException('$field must be a boolean.');
  }
  return value;
}

bool? optionalNullableBool(Object? value, String field) {
  if (value == null) return null;
  if (value is! bool) {
    throw ConfigInputException('$field must be a boolean.');
  }
  return value;
}

int optionalInt(
  Object? value,
  String field, {
  required int defaultValue,
  required int min,
  required int max,
}) {
  if (value == null) return defaultValue;
  if (value is! int || value < min || value > max) {
    throw ConfigInputException(
      '$field must be an integer between $min and $max.',
    );
  }
  return value;
}

int? optionalNullableInt(
  Object? value,
  String field, {
  required int min,
  required int max,
}) {
  if (value == null) return null;
  return optionalInt(value, field, defaultValue: min, min: min, max: max);
}

List<String> optionalStringList(Object? value, String field) {
  if (value == null) return const [];
  if (value is! List) {
    throw ConfigInputException('$field must be an array of strings.');
  }
  return [
    for (final item in value)
      if (item is String)
        item
      else
        throw ConfigInputException('$field entries must be strings.'),
  ];
}
