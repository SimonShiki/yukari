import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/network_components.dart';

import '../../../controllers/networks/network_editor_controller.dart';
import '../../../controllers/networks/editor_security.dart';
import '../../../l10n/l10n.dart';
import '../../../utils/validator.dart';
import '../../../widgets/form_section/form_section.dart';
import '../../../widgets/form_section/form_segments.dart';
import '../../../widgets/list_editor/list_editor_segments.dart';
import '../../../widgets/metadata_chip/metadata_chip.dart';
import '../../../widgets/overflow_text/overflow_text.dart';
import 'editor_fields.dart';
import 'vpn_portal_client_dialog.dart';

/// VPN Portal: WireGuard clients joining without EasyTier.
class AdvancedVpnPortalSection extends StatelessWidget {
  const AdvancedVpnPortalSection({
    super.key,
    required this.controller,
    this.badge,
    this.forceExpanded,
  });

  final NetworkEditorController controller;
  final Widget? badge;
  final bool? forceExpanded;

  Future<void> _addClient(BuildContext context) async {
    final created = await showVpnPortalClientDialog(
      context,
      suggestedGroups: controller.aclDeclaredGroups.peek(),
    );
    if (created != null) controller.setVpnPortalClient(created);
  }

  Future<void> _editClient(
    BuildContext context,
    int index,
    VpnPortalClient client,
  ) async {
    final updated = await showVpnPortalClientDialog(
      context,
      client: client,
      suggestedGroups: controller.aclDeclaredGroups.peek(),
    );
    if (updated != null) controller.setVpnPortalClient(updated, index: index);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final enabled = controller.select(
      'vpnPortal.enabled',
      (n) => n.vpnPortal?.enabled ?? false,
      false,
    );
    final listen = controller.select(
      'vpnPortal.listen',
      (n) => n.vpnPortal?.wireguardListen ?? '',
      '',
    );
    return SignalBuilder(
      builder: (context) {
        final isEnabled = enabled.value;
        final clients = controller.vpnPortalClients.value;
        final showClients = isEnabled || clients.isNotEmpty;
        final colors = Theme.of(context).colorScheme;
        return FormSection(
          title: l10n.advancedVpnPortal,
          icon: Icons.vpn_lock_rounded,
          description: l10n.advancedVpnPortalDescription,
          collapsible: true,
          forceExpanded: forceExpanded,
          badge: badge,
          footer: showClients
              ? M3EButton.icon(
                  onPressed: () => _addClient(context),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(l10n.advancedVpnPortalAddClient),
                  style: M3EButtonStyle.tonal,
                )
              : null,
          children: [
            SwitchSegment(
              key: const ValueKey('vpnPortalEnabled'),
              icon: Icons.vpn_lock_rounded,
              title: l10n.advancedEnableVpnPortal,
              subtitle: l10n.advancedEnableVpnPortalSubtitle,
              value: isEnabled,
              onChanged: controller.setVpnPortal,
            ),
            SignalBuilder(
              key: const ValueKey('wireguardListen'),
              builder: (context) => EditorTextField(
                label: l10n.advancedWireguardListen,
                hint: '0.0.0.0:22022',
                helper: l10n.advancedWireguardListenHelper,
                value: listen.value,
                enabled: isEnabled,
                validator: validateSocketAddress,
                onSaved: (value) => controller.setWireguardListen(value.trim()),
              ),
            ),
            if (showClients)
              if (clients.isEmpty)
                EmptyListSegment(
                  key: const ValueKey('vpnPortalNoClients'),
                  icon: Icons.devices_outlined,
                  text: l10n.advancedVpnPortalNoClients,
                )
              else
                for (var i = 0; i < clients.length; i++)
                  InkWell(
                    key: ValueKey('vpn-client-$i-${clients[i].name}'),
                    onTap: () => _editClient(context, i, clients[i]),
                    onHighlightChanged: (pressed) =>
                        FormSegments.notifyPressed(context, pressed),
                    child: M3EListItem(
                      leading: M3EContainer(
                        Shapes.c9SidedCookie,
                        width: 40,
                        height: 40,
                        color: colors.secondaryContainer,
                        child: Icon(
                          Icons.devices_rounded,
                          size: 20,
                          color: colors.onSecondaryContainer,
                        ),
                      ),
                      headline: OverflowText(clients[i].name),
                      supportingText: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(clients[i].virtualIp),
                          for (final group in clients[i].groups)
                            MetadataChip(group),
                        ],
                      ),
                      trailing: IconButton(
                        tooltip: l10n.advancedVpnPortalDeleteClient,
                        onPressed: () => controller.removeVpnPortalClient(i),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ),
                  ),
          ],
        );
      },
    );
  }
}
