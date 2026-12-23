import 'package:yukari_core/models/acl.dart';

import '../../../l10n/l10n.dart';

/// Localized label for an ACL chain direction.
String aclChainTypeLabel(AclChainType type, AppLocalizations l10n) =>
    switch (type) {
      AclChainType.inbound => l10n.aclDirectionInbound,
      AclChainType.outbound => l10n.aclDirectionOutbound,
      AclChainType.forward => l10n.aclDirectionForward,
    };

/// Localized short label for an ACL action.
String aclActionLabel(AclAction action, AppLocalizations l10n) =>
    switch (action) {
      AclAction.allow => l10n.aclActionAllow,
      AclAction.drop => l10n.aclActionDrop,
      AclAction.noop => l10n.aclActionNoop,
    };

/// Localized label for a chain's default policy action.
String aclDefaultActionLabel(AclAction action, AppLocalizations l10n) =>
    switch (action) {
      AclAction.allow => l10n.aclDefaultAllow,
      AclAction.drop => l10n.aclDefaultDrop,
      AclAction.noop => l10n.aclDefaultNoop,
    };

/// Localized label for an ACL protocol.
String aclProtocolLabel(AclProtocol protocol, AppLocalizations l10n) =>
    switch (protocol) {
      AclProtocol.any => l10n.aclProtocolAny,
      AclProtocol.unspecified => l10n.aclProtocolUnspecified,
      AclProtocol.tcp => 'TCP',
      AclProtocol.udp => 'UDP',
      AclProtocol.icmp => 'ICMP',
      AclProtocol.icmpv6 => 'ICMPv6',
    };

/// Formats an [AclRule]'s non-empty match conditions as a concise summary line.
String formatAclRuleSummary(AclRule rule, AppLocalizations l10n) {
  final sourceParts = <String>[
    if (rule.sourceGroups.isNotEmpty)
      l10n.aclSummaryGroupPrefix(rule.sourceGroups.join(',')),
    if (rule.sourceIps.isNotEmpty) rule.sourceIps.join(','),
    if (rule.sourcePorts.isNotEmpty) ':${rule.sourcePorts.join(',')}',
  ];
  final destParts = <String>[
    if (rule.destinationGroups.isNotEmpty)
      l10n.aclSummaryGroupPrefix(rule.destinationGroups.join(',')),
    if (rule.destinationIps.isNotEmpty) rule.destinationIps.join(','),
    if (rule.ports.isNotEmpty) ':${rule.ports.join(',')}',
  ];

  final hasSource = sourceParts.isNotEmpty;
  final hasDest = destParts.isNotEmpty;
  final primary = switch ((hasSource, hasDest)) {
    (true, true) =>
      '${l10n.aclSummarySource(sourceParts.join(' '))} → '
          '${l10n.aclSummaryDestination(destParts.join(' '))}',
    (true, false) => l10n.aclSummarySource(sourceParts.join(' ')),
    (false, true) => l10n.aclSummaryDestination(destParts.join(' ')),
    (false, false) => l10n.aclSummaryAllTraffic,
  };

  final extras = <String>[
    if (rule.stateful) l10n.aclSummaryStateful,
    if (rule.rateLimit > 0)
      rule.burstLimit > 0
          ? l10n.aclSummaryRateLimitBurst(rule.rateLimit, rule.burstLimit)
          : l10n.aclSummaryRateLimit(rule.rateLimit),
  ];

  return extras.isEmpty ? primary : '$primary · ${extras.join(' · ')}';
}
