part of 'app_proxy_android.dart';

/// Maximum Linux UID matched by `ip rule uidrange`.
const maxLinuxUid = 2147483647;

typedef UidRange = ({int start, int end});

/// Sorts unique UIDs in `[0, maxUid]` and merges adjacent UIDs into ranges.
List<UidRange> mergeUidRanges(
  Iterable<int> uids, {
  int maxUid = maxLinuxUid,
}) {
  final sorted = [
    for (final uid in uids.toSet())
      if (uid >= 0 && uid <= maxUid) uid,
  ]..sort();
  if (sorted.isEmpty) return const [];
  final ranges = <UidRange>[];
  var start = sorted.first;
  var end = start;
  for (var i = 1; i < sorted.length; i++) {
    final next = sorted[i];
    if (next == end + 1) {
      end = next;
    } else {
      ranges.add((start: start, end: end));
      start = next;
      end = next;
    }
  }
  ranges.add((start: start, end: end));
  return ranges;
}

/// Computes minimal complementary UID ranges in `[0, maxUid]` excluding all
/// positive [deniedUids]. UID `0` is never excluded so root/netd Magic DNS
/// continues to work.
List<UidRange> complementUidRanges(
  Iterable<int> deniedUids, {
  int maxUid = maxLinuxUid,
}) {
  final sorted = [
    for (final uid in deniedUids.toSet())
      if (uid > 0 && uid <= maxUid) uid,
  ]..sort();
  if (sorted.isEmpty) return [(start: 0, end: maxUid)];
  final ranges = <UidRange>[];
  var cursor = 0;
  for (final denied in sorted) {
    if (cursor < denied) ranges.add((start: cursor, end: denied - 1));
    cursor = denied + 1;
  }
  if (cursor <= maxUid) ranges.add((start: cursor, end: maxUid));
  return ranges;
}

/// Computes `uidrange` rules for [config] and [resolvedUids].
///
/// Returns `null` when a single `from all lookup main` rule should be used.
List<UidRange>? routingUidRanges(AppProxyConfig config, Set<int> resolvedUids) =>
    switch (config.mode) {
      AppProxyMode.all => null,
      AppProxyMode.deny =>
        resolvedUids.isEmpty ? null : complementUidRanges(resolvedUids),
      AppProxyMode.allow => mergeUidRanges({0, ...resolvedUids}),
    };

/// Parses `/data/system/packages.list` into a map of `packageName -> appId`.
Map<String, int> parsePackagesList(String content) {
  final result = <String, int>{};
  for (final rawLine in content.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    final parts = line.split(RegExp(r'\s+'));
    if (parts.length < 2) continue;
    final uid = int.tryParse(parts[1]);
    if (uid != null && uid > 0) result[parts[0]] = uid;
  }
  return result;
}
