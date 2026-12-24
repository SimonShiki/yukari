import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../controllers/share/qr_share_send_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../share/share_options.dart';
import '../../../widgets/card_surface/card_surface.dart';
import '../../../widgets/form_section/form_segments.dart';
import '../../../widgets/choice_group/choice_group.dart';
import 'share_guest_options.dart';
import 'share_peer_picker.dart';
import 'share_self_peer_options.dart';

/// Customizations a sender can toggle on a network share: admin/guest mode,
/// direct connection (self peer), initial peer selection, and optional configs.
class ShareExtraOptions extends StatelessWidget {
  const ShareExtraOptions({super.key, required this.controller});

  final QrShareSendController controller;

  @override
  Widget build(BuildContext context) {
    final extras = controller.extras;
    final hasAny =
        extras.guestModeAvailable ||
        extras.selfPeer ||
        extras.selectablePeers.length > 1 ||
        extras.dnsConfigs ||
        extras.transportConfigs ||
        extras.stunConfigs;
    if (!hasAny) return const SizedBox.shrink();
    final l10n = context.l10n;
    return CardSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (extras.guestModeAvailable)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Text(
                    l10n.shareModeLabel,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  SignalBuilder(
                    builder: (context) => ChoiceGroup(
                      semanticLabel: l10n.shareModeLabel,
                      selectedIndex: controller.shareMode.value.index,
                      enabled:
                          !controller.exporting.value &&
                          !controller.issuingGuest.value,
                      labels: [l10n.shareModeMember, l10n.shareModeGuest],
                      onSelected: (index) =>
                          controller.setShareMode(ShareMode.values[index]),
                    ),
                  ),
                ],
              ),
            ),
          if (extras.guestModeAvailable)
            SignalBuilder(
              builder: (context) =>
                  controller.shareMode.value == ShareMode.guest
                  ? ShareGuestOptions(controller: controller)
                  : const SizedBox.shrink(),
            ),
          if (extras.selfPeer) ShareSelfPeerOptions(controller: controller),
          if (extras.selectablePeers.length > 1)
            SharePeerPicker(controller: controller),
          if (extras.dnsConfigs)
            SignalBuilder(
              builder: (context) => SwitchSegment(
                icon: Icons.dns_outlined,
                title: l10n.shareSendIncludeDns,
                subtitle: l10n.shareSendIncludeDnsHint,
                value: controller.includeDns.value,
                enabled: !controller.exporting.value,
                onChanged: controller.setIncludeDns,
              ),
            ),
          if (extras.transportConfigs)
            SignalBuilder(
              builder: (context) => SwitchSegment(
                icon: Icons.tune_rounded,
                title: l10n.shareSendIncludeTransport,
                subtitle: l10n.shareSendIncludeTransportHint,
                value: controller.includeTransport.value,
                enabled: !controller.exporting.value,
                onChanged: controller.setIncludeTransport,
              ),
            ),
          if (extras.stunConfigs)
            SignalBuilder(
              builder: (context) => SwitchSegment(
                icon: Icons.router_outlined,
                title: l10n.shareSendIncludeStun,
                subtitle: l10n.shareSendIncludeStunHint,
                value: controller.includeStun.value,
                enabled: !controller.exporting.value,
                onChanged: controller.setIncludeStun,
              ),
            ),
        ],
      ),
    );
  }
}
