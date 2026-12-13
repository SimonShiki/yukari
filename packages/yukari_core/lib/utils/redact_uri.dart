/// Redacts embedded `user:password@` credentials from [uri].
Uri redactUriCredentials(Uri uri) {
  if (uri.userInfo.isEmpty) return uri;
  return uri.replace(userInfo: '***');
}

/// Redacts embedded `user:password@` credentials from a URI string [raw],
/// returning [raw] unchanged if it does not parse or has no `userInfo`.
String redactUriString(String raw) {
  final parsed = Uri.tryParse(raw);
  if (parsed == null || parsed.userInfo.isEmpty) return raw;
  return redactUriCredentials(parsed).toString();
}
