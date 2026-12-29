import 'package:yukari_core/utils/toml_table_reader.dart';

import '../errors.dart';

T _read<T>(T Function() reader) {
  try {
    return reader();
  } on FormatException catch (error) {
    throw ConfigInputException('${error.message}.');
  }
}

String requireString(Object? value, String field) =>
    _read(() => reqString(value, field));

String requireNonEmptyString(Object? value, String field) {
  final text = requireString(value, field).trim();
  if (text.isEmpty) {
    throw ConfigInputException('$field cannot be empty.');
  }
  return text;
}

String? optionalString(Object? value, String field) =>
    _read(() => optString(value, field));

bool optionalBool(Object? value, String field, {required bool defaultValue}) =>
    optionalNullableBool(value, field) ?? defaultValue;

bool? optionalNullableBool(Object? value, String field) =>
    _read(() => optBool(value, field));

int optionalInt(
  Object? value,
  String field, {
  required int defaultValue,
  required int min,
  required int max,
}) {
  final parsed = _read(() => optInt(value, field));
  if (parsed == null) return defaultValue;
  if (parsed < min || parsed > max) {
    throw ConfigInputException(
      '$field must be an integer between $min and $max.',
    );
  }
  return parsed;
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

List<String> optionalStringList(Object? value, String field) =>
    _read(() => optStringList(value, field));
