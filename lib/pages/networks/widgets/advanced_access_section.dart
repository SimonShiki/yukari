import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../controllers/networks/network_editor_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../utils/validator.dart';
import '../../../widgets/form_section/form_section.dart';
import '../../../widgets/form_section/form_segments.dart';
import '../acl/acl_editor_page.dart';
import 'editor_fields.dart';

/// Access Control: private mode, port whitelists, and entry to the ACL editor.
class AdvancedAccessSection extends StatelessWidget {
  const AdvancedAccessSection({
    super.key,
    required this.controller,
    this.badge,
    this.forceExpanded,
  });

  final NetworkEditorController controller;
  final Widget? badge;
  final bool? forceExpanded;

  void _openAclEditor(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AclEditorPage(
          networkName: controller.name.peek(),
          networkId: controller.id,
          backend: controller.activeBackend,
          runningInstances: controller.runningInstances,
          initialAcl: controller.working.peek()?.acl,
          onChanged: controller.setAcl,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final network = controller.working.value!;
    final aclSummary = controller.aclSummary;
    return FormSection(
      title: l10n.advancedAccessControl,
      icon: Icons.shield_rounded,
      description: l10n.advancedAccessControlDescription,
      collapsible: true,
      forceExpanded: forceExpanded,
      badge: badge,
      children: [
        EditorSwitch(
          icon: Icons.lock_outline_rounded,
          controller: controller,
          name: 'flags.privateMode',
          read: (n) => n.flags.privateMode,
          write: (n, value) => n.flags.privateMode = value,
          title: l10n.advancedPrivateMode,
          subtitle: l10n.advancedPrivateModeSubtitle,
        ),
        EditorLinesField(
          label: l10n.advancedTcpWhitelist,
          helper: l10n.advancedTcpWhitelistHelper,
          hint: l10n.advancedTcpWhitelistHint,
          initialValue: network.tcpWhitelist.join('\n'),
          validateLine: validatePortRange,
          onSaved: (lines) => controller.update((n) => n.tcpWhitelist = lines),
        ),
        EditorLinesField(
          label: l10n.advancedUdpWhitelist,
          helper: l10n.advancedUdpWhitelistHelper,
          hint: l10n.advancedUdpWhitelistHint,
          initialValue: network.udpWhitelist.join('\n'),
          validateLine: validatePortRange,
          onSaved: (lines) => controller.update((n) => n.udpWhitelist = lines),
        ),
        InkWell(
          onTap: () => _openAclEditor(context),
          onHighlightChanged: (pressed) =>
              FormSegments.notifyPressed(context, pressed),
          child: M3EListItem(
            leading: M3EContainer(
              Shapes.c9SidedCookie,
              width: 40,
              height: 40,
              color: colors.secondaryContainer,
              child: Icon(
                Icons.policy_outlined,
                size: 20,
                color: colors.onSecondaryContainer,
              ),
            ),
            headline: Text(l10n.advancedAcl),
            supportingText: SignalBuilder(
              builder: (context) {
                final summary = aclSummary.value;
                return Text(
                  summary == null
                      ? l10n.advancedAclUnconfigured
                      : l10n.advancedAclSummary(
                          summary.chains,
                          summary.rules,
                          summary.groups,
                        ),
                );
              },
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
          ),
        ),
      ],
    );
  }
}
