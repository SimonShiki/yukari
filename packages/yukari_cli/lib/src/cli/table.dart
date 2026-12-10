import 'dart:convert';

/// Formats a list of [rows] with [headers] into aligned plain-text columns.
String formatTable(List<String> headers, List<List<String>> rows) {
  final widths = [
    for (var i = 0; i < headers.length; i++)
      [
        headers[i].length,
        for (final row in rows)
          if (i < row.length) row[i].length,
      ].reduce((a, b) => a > b ? a : b),
  ];

  String formatRow(List<String> cells) => [
    for (var i = 0; i < headers.length; i++)
      (i < cells.length ? cells[i] : '').padRight(widths[i]),
  ].join('  ').trimRight();

  final buffer = StringBuffer()
    ..writeln(formatRow(headers))
    ..writeln(formatRow([for (final w in widths) '-' * w]));
  for (final row in rows) {
    buffer.writeln(formatRow(row));
  }
  return buffer.toString().trimRight();
}

/// Formats key-value pairs with aligned keys.
String formatKeyValues(List<(String, Object?)> pairs) {
  final width = pairs
      .map((p) => p.$1.length)
      .fold<int>(0, (a, b) => a > b ? a : b);
  return [
    for (final (key, value) in pairs)
      '${'$key:'.padRight(width + 2)}${value ?? '-'}',
  ].join('\n');
}

/// Encodes [data] as indented JSON for CLI `--json` output.
String encodeJsonOutput(Object? data) =>
    const JsonEncoder.withIndent('  ').convert(data);
