import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/peer_card_data.dart';

/// Formats a positive remaining lease duration compactly, e.g. `2h15m`.
String formatLeaseRemaining(Duration remaining) {
  final days = remaining.inDays;
  final hours = remaining.inHours.remainder(24);
  final minutes = remaining.inMinutes.remainder(60);
  if (days >= 1) return '${days}d${hours > 0 ? '${hours}h' : ''}';
  if (hours >= 1) return '${hours}h${minutes > 0 ? '${minutes}m' : ''}';
  if (minutes >= 1) return '${minutes}m';
  return '<1m';
}

/// Formats a UTC expiry timestamp in local time as `YYYY-MM-DD HH:mm`.
String formatLeaseExpiryTimestamp(DateTime utcTime) {
  final local = utcTime.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

/// Formats full lease expiry and permission details for tooltips.
String formatLeaseTooltip(
  PeerLeaseInfo lease,
  AppLocalizations l10n,
  DateTime now,
) {
  final expiresAt = lease.expiresAt;
  final expiryLine = switch (expiresAt) {
    null => l10n.credentialExpiresNever,
    final time when lease.isExpiredAt(now) => l10n.credentialExpiredAt(
      formatLeaseExpiryTimestamp(time),
    ),
    final time => l10n.credentialExpiresAt(formatLeaseExpiryTimestamp(time)),
  };
  return [
    expiryLine,
    if (lease.groups.isNotEmpty)
      l10n.credentialTooltipGroups(lease.groups.join(', ')),
    lease.reusable
        ? l10n.credentialTooltipUsageReusable
        : l10n.credentialTooltipUsageOneTime,
    lease.allowRelay
        ? l10n.credentialTooltipRelayAllowed
        : l10n.credentialTooltipRelayDenied,
    if (lease.allowedProxyCidrs.isNotEmpty)
      l10n.credentialTooltipProxyCidrs(lease.allowedProxyCidrs.join(', ')),
  ].join('\n');
}

/// Builds the lease tag shown on an online matched [PeerCard].
PeerTag buildLeaseTag(
  PeerLeaseInfo lease,
  AppLocalizations l10n,
  DateTime now,
) {
  final remaining = lease.remainingAt(now);
  final label = switch (remaining) {
    null => l10n.peerLeasePermanent(lease.credentialId),
    final d when d <= Duration.zero => l10n.peerLeaseExpired(
      lease.credentialId,
    ),
    final d => l10n.peerLeaseRemaining(
      lease.credentialId,
      formatLeaseRemaining(d),
    ),
  };
  final caution = lease.isExpiredAt(now) || lease.isExpiringSoonAt(now);
  return PeerTag(
    Icons.key_rounded,
    label,
    formatLeaseTooltip(lease, l10n, now),
    caution ? PeerTagTone.caution : null,
  );
}

/// Builds the lease timing tag shown on an unmatched or expired credential row.
PeerTag buildUnmatchedLeaseTag(
  PeerLeaseInfo lease,
  AppLocalizations l10n,
  DateTime now,
) {
  final remaining = lease.remainingAt(now);
  final expiresAt = lease.expiresAt;
  final label = switch ((remaining, expiresAt)) {
    (null, _) || (_, null) => l10n.credentialPermanent,
    (final d?, final time?) when d <= Duration.zero => l10n.credentialExpiredAt(
      formatLeaseExpiryTimestamp(time),
    ),
    (final d?, _) => l10n.credentialRemaining(formatLeaseRemaining(d)),
  };
  final caution = lease.isExpiredAt(now) || lease.isExpiringSoonAt(now);
  return PeerTag(
    Icons.schedule_rounded,
    label,
    formatLeaseTooltip(lease, l10n, now),
    caution ? PeerTagTone.caution : null,
  );
}
