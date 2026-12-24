import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../controllers/share/qr_share_send_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../share/share_self_peer.dart';

/// Filter chips allowing the sender to choose which initial peers travel with
/// a single-network share.
class SharePeerPicker extends StatelessWidget {
  const SharePeerPicker({super.key, required this.controller});

  final QrShareSendController controller;

  @override
  Widget build(BuildContext context) {
    final peers = controller.extras.selectablePeers;
    if (peers.length <= 1) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return SignalBuilder(
      builder: (context) {
        final mode = controller.selfPeerMode.value;
        if (mode == SelfPeerMode.directOnly) return const SizedBox.shrink();
        final excluded = controller.excludedPeerIndices.value;
        final includedCount = peers.length - excluded.length;
        final exporting = controller.exporting.value;
        final canDropAllRelays =
            mode == SelfPeerMode.append &&
            (!controller.extras.selfPeerNeedsHost ||
                (controller.selfHost.value.trim().isNotEmpty &&
                    !controller.selfHostInvalid.value));
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Text(
                l10n.shareSendPeersSection,
                style: theme.textTheme.titleSmall,
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < peers.length; i++)
                    FilterChip(
                      label: Text(peers[i].url.toString()),
                      selected: !excluded.contains(i),
                      onSelected:
                          exporting ||
                              (!excluded.contains(i) &&
                                  includedCount <= 1 &&
                                  !canDropAllRelays)
                          ? null
                          : (selected) =>
                                controller.togglePeerIncluded(i, selected),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
