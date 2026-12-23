import 'package:yukari_core/models/network_flags.dart'
    show EncryptionAlgorithm;

import '../../../l10n/generated/app_localizations.dart';
import '../../../share/share_configs.dart';

/// Concise address-family summary for a shared network's configs, or null when
/// everything is at default IPv4/IPv6 settings.
String? formatAddressFamilySummary(
  SharedConfigs configs,
  AppLocalizations l10n,
) {
  final parts = <String>[];
  if (!configs.dhcp) {
    parts.add(
      configs.dhcpIpv4Cidr != null
          ? '${l10n.shareConfigNoIp} (${configs.dhcpIpv4Cidr})'
          : l10n.shareConfigNoIp,
    );
  } else if (configs.dhcpIpv4Cidr case final cidr?) {
    parts.add('DHCP $cidr');
  } else if (configs.dhcpv6 || !configs.enableIpv6) {
    parts.add(l10n.shareConfigDhcpAuto);
  }

  if (!configs.enableIpv6) {
    parts.add(
      configs.dhcpIpv6Cidr != null
          ? '${l10n.shareConfigIpv6Disabled} (DHCPv6 ${configs.dhcpIpv6Cidr})'
          : configs.dhcpv6
          ? '${l10n.shareConfigIpv6Disabled} (DHCPv6)'
          : l10n.shareConfigIpv6Disabled,
    );
  } else if (configs.dhcpv6) {
    parts.add(
      configs.dhcpIpv6Cidr != null
          ? 'DHCPv6 ${configs.dhcpIpv6Cidr}'
          : 'DHCPv6',
    );
  }
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Concise security & encryption summary, or null when using default AES-GCM
/// without secure/private mode.
String? formatSecuritySummary(
  SharedConfigs configs,
  AppLocalizations l10n, {
  bool isReceiver = false,
  bool isGuest = false,
}) {
  final parts = <String>[];
  if (!configs.enableEncryption) {
    parts.add(l10n.shareConfigEncryptionOff);
  } else if (configs.encryptionAlgorithm != EncryptionAlgorithm.aesGcm) {
    parts.add(switch (configs.encryptionAlgorithm) {
      EncryptionAlgorithm.xor => 'XOR',
      EncryptionAlgorithm.aesGcm => 'AES-GCM',
      EncryptionAlgorithm.aes256Gcm => 'AES-256-GCM',
      EncryptionAlgorithm.chacha20 => 'ChaCha20',
    });
  }
  if (configs.secureMode) {
    parts.add(
      isReceiver && !isGuest
          ? l10n.shareConfigSecureModeNewKey
          : l10n.shareConfigSecureMode,
    );
  }
  if (configs.privateMode) {
    parts.add(l10n.shareConfigPrivateMode);
  }
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Concise optional-features summary (Magic DNS, transport, STUN), or null
/// when none are included.
String? formatOptionalConfigsSummary(
  SharedConfigs configs,
  AppLocalizations l10n,
) {
  final parts = <String>[];
  if (configs.acceptDns) {
    parts.add(
      configs.dnsZone != null
          ? '${l10n.shareConfigMagicDns} (${configs.dnsZone})'
          : l10n.shareConfigMagicDns,
    );
  }
  if (configs.hasTransport) {
    parts.add(l10n.shareConfigTransport);
  }
  if (configs.hasStun) {
    parts.add(l10n.shareConfigStun);
  }
  return parts.isEmpty ? null : parts.join(' · ');
}
