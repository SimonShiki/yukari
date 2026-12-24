import 'dart:async';

import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/network_components.dart';

import '../../../controllers/share/qr_share_send_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../utils/credential_format.dart';

/// Prompts the user to enable secure mode before issuing guest credentials.
class ShareGuestSecureModeGate extends StatelessWidget {
  const ShareGuestSecureModeGate({super.key, required this.controller});

  final QrShareSendController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            spacing: 12,
            children: [
              Icon(Icons.security_rounded, color: colors.primary),
              Expanded(
                child: Text(
                  l10n.shareGuestSecureModeRequired,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
              ),
            ],
          ),
          SignalBuilder(
            builder: (context) {
              final enabling = controller.enablingSecureMode.value;
              return M3EButton.icon(
                onPressed: enabling
                    ? null
                    : () => unawaited(controller.enableSecureMode()),
                icon: enabling
                    ? const M3ELoadingIndicator(
                        constraints: BoxConstraints.tightFor(
                          width: 18,
                          height: 18,
                        ),
                      )
                    : const Icon(Icons.shield_outlined),
                label: Text(l10n.shareGuestEnableSecureMode),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Summary banner shown once a guest credential has been issued or reopened.
class ShareGuestIssuedSummary extends StatelessWidget {
  const ShareGuestIssuedSummary({
    super.key,
    required this.controller,
    required this.credential,
  });

  final QrShareSendController controller;
  final ManagedCredential credential;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final expiryText = credential.expiryUnix == 0
        ? l10n.credentialExpiresNever
        : l10n.credentialExpiresAt(
            formatLeaseExpiryTimestamp(
              DateTime.fromMillisecondsSinceEpoch(
                credential.expiryUnix * 1000,
                isUtc: true,
              ),
            ),
          );
    final banner = controller.isReShowingExistingCredential
        ? l10n.shareGuestExistingBanner(credential.id)
        : l10n.shareGuestIssuedBanner(credential.id);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(
                Icons.verified_user_rounded,
                size: 18,
                color: colors.primary,
              ),
              Expanded(
                child: Text(
                  banner,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ],
          ),
          Text(
            expiryText,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.onSurfaceVariant),
          ),
          if (credential.groups.isNotEmpty)
            Text(
              l10n.credentialTooltipGroups(credential.groups.join(', ')),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          Text(
            [
              credential.reusable
                  ? l10n.credentialTooltipUsageReusable
                  : l10n.credentialTooltipUsageOneTime,
              credential.allowRelay
                  ? l10n.credentialTooltipRelayAllowed
                  : l10n.credentialTooltipRelayDenied,
            ].join(' · '),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.onSurfaceVariant),
          ),
          if (credential.allowedProxyCidrs.isNotEmpty)
            Text(
              l10n.credentialTooltipProxyCidrs(
                credential.allowedProxyCidrs.join(', '),
              ),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}
