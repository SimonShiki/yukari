import 'dart:io' show InternetAddress, InternetAddressType;

import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../controllers/share/qr_share_send_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../share/share_host_candidates.dart';
import '../../../share/share_options.dart';
import '../../../share/share_self_peer.dart';
import '../../../widgets/form_section/form_segments.dart';
import '../../../widgets/choice_group/choice_group.dart';

/// Direct-connection (self peer) controls: mode selector, reachable host
/// input with LAN/STUN suggestions, and public-key pinning toggle.
class ShareSelfPeerOptions extends StatefulWidget {
  const ShareSelfPeerOptions({super.key, required this.controller});

  final QrShareSendController controller;

  @override
  State<ShareSelfPeerOptions> createState() => _ShareSelfPeerOptionsState();
}

class _ShareSelfPeerOptionsState extends State<ShareSelfPeerOptions> {
  late final TextEditingController _hostController = TextEditingController(
    text: widget.controller.selfHost.peek(),
  );

  @override
  void dispose() {
    _hostController.dispose();
    super.dispose();
  }

  void _pickHost(String host) {
    _hostController.text = host;
    widget.controller.setSelfHost(host);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final extras = controller.extras;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Text(
                l10n.shareSendDirectConnection,
                style: theme.textTheme.titleSmall,
              ),
              if (extras.selfPeerRequired)
                Text(
                  l10n.shareSendDirectRequiredHint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else
                SignalBuilder(
                  builder: (context) => ChoiceGroup(
                    semanticLabel: l10n.shareSendDirectConnection,
                    selectedIndex: controller.selfPeerMode.value.index,
                    enabled: !controller.exporting.value,
                    labels: [
                      l10n.shareSendDirectOff,
                      l10n.shareSendDirectAdd,
                      l10n.shareSendDirectOnly,
                    ],
                    onSelected: (index) =>
                        controller.setSelfPeerMode(SelfPeerMode.values[index]),
                  ),
                ),
            ],
          ),
        ),
        SignalBuilder(
          builder: (context) {
            if (controller.selfPeerMode.value == SelfPeerMode.off) {
              return const SizedBox.shrink();
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (extras.selfPeerNeedsHost) _hostPicker(context),
                SignalBuilder(
                  builder: (context) {
                    if (!controller.selfPublicKeyAvailable.value) {
                      return const SizedBox.shrink();
                    }
                    final isGuest =
                        controller.shareMode.value == ShareMode.guest;
                    return SwitchSegment(
                      icon: Icons.key_outlined,
                      title: l10n.shareSendIncludePublicKey,
                      subtitle: isGuest
                          ? l10n.shareSendIncludePublicKeyForcedHint
                          : l10n.shareSendIncludePublicKeyHint,
                      value: isGuest
                          ? true
                          : controller.includeSelfPublicKey.value,
                      enabled: !isGuest && !controller.exporting.value,
                      onChanged: controller.setIncludeSelfPublicKey,
                    );
                  },
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _hostPicker(BuildContext context) {
    final controller = widget.controller;
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          SignalBuilder(
            builder: (context) => TextField(
              controller: _hostController,
              enabled: !controller.exporting.value,
              decoration: InputDecoration(
                labelText: l10n.shareSendSelfHostLabel,
                hintText: l10n.shareSendSelfHostHint,
                helperText: l10n.shareSendSelfHostHelper,
                errorText: controller.selfHostInvalid.value
                    ? l10n.validationHost
                    : null,
                helperMaxLines: 2,
                border: const OutlineInputBorder(),
              ),
              onChanged: controller.setSelfHost,
            ),
          ),
          SignalBuilder(
            builder: (context) {
              final candidates = controller.hostCandidates.value.where(
                (c) =>
                    controller.extras.supportsIpv6Host ||
                    InternetAddress.tryParse(c.host)?.type !=
                        InternetAddressType.IPv6,
              );
              final probing = controller.probingPublicHost.value;
              final hasPublic = candidates.any(
                (c) => c.kind == HostCandidateKind.publicIpv4,
              );
              return Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final candidate in candidates)
                    ActionChip(
                      avatar: Icon(
                        candidate.kind == HostCandidateKind.publicIpv4
                            ? Icons.public_rounded
                            : Icons.lan_outlined,
                        size: 16,
                      ),
                      label: Text(candidate.host),
                      onPressed: controller.exporting.value
                          ? null
                          : () => _pickHost(candidate.host),
                    ),
                  if (!hasPublic)
                    ActionChip(
                      avatar: probing
                          ? const M3ELoadingIndicator(
                              constraints: BoxConstraints.tightFor(
                                width: 14,
                                height: 14,
                              ),
                            )
                          : const Icon(Icons.public_rounded, size: 16),
                      label: Text(l10n.shareSendDetectPublicIp),
                      onPressed: probing || controller.exporting.value
                          ? null
                          : controller.detectPublicAddress,
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
