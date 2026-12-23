import 'package:flutter/services.dart';
import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/acl.dart';

import '../../../controllers/networks/acl_editor_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/dialog/confirm_dialog.dart';
import '../../../widgets/form_section/form_section.dart';
import '../../../widgets/list_editor/list_editor_segments.dart';
import 'acl_group_dialog.dart';
import 'acl_group_members_section.dart';

/// Groups tab of [AclEditorPage]: declared group identities and local members.
class AclGroupsTab extends StatelessWidget {
  const AclGroupsTab({super.key, required this.controller});

  final AclEditorController controller;

  Future<void> _editGroup(
    BuildContext context,
    int index,
    AclGroupIdentity group,
  ) async {
    final existing = [
      for (var i = 0; i < controller.declares.peek().length; i++)
        if (i != index) controller.declares.peek()[i].groupName.trim(),
    ];
    final updated = await showAclGroupDialog(
      context,
      group: group,
      existingNames: existing,
      onGenerateSecret: controller.generateGroupSecret,
    );
    if (updated != null) controller.updateGroup(index, updated);
  }

  Future<void> _deleteGroup(
    BuildContext context,
    int index,
    AclGroupIdentity group,
  ) async {
    final refs = controller.rulesReferencingGroupCount(group.groupName);
    if (refs > 0) {
      final l10n = context.l10n;
      final confirmed = await showConfirmDialog(
        context,
        icon: Icons.delete_outline_rounded,
        title: l10n.aclDeleteGroupTitle(group.groupName),
        message: l10n.aclDeleteGroupReferencedDescription(refs),
        confirmLabel: l10n.aclDeleteGroup,
        destructive: true,
      );
      if (!confirmed || !context.mounted) return;
    }
    controller.removeGroup(index);
  }

  Future<void> _copySecret(BuildContext context, AclGroupIdentity group) async {
    if (group.groupSecret.isEmpty) return;
    final message = context.l10n.aclGroupSecretCopied;
    await Clipboard.setData(ClipboardData(text: group.groupSecret));
    if (!context.mounted) return;
    controller.showMessage?.call(message);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 32,
            children: [
              SignalBuilder(
                builder: (context) {
                  final declares = controller.declares.value;
                  return FormSection(
                    title: l10n.aclGroupsDeclaresTitle,
                    icon: Icons.groups_rounded,
                    description: l10n.aclGroupsDeclaresDescription,
                    children: [
                      if (declares.isEmpty)
                        EmptyListSegment(
                          icon: Icons.groups_outlined,
                          text: l10n.aclGroupsDeclaresEmpty,
                        )
                      else
                        for (var i = 0; i < declares.length; i++)
                          M3EListItem(
                            key: ValueKey('acl-group-${declares[i].groupName}'),
                            leading: M3EContainer(
                              Shapes.c9SidedCookie,
                              width: 40,
                              height: 40,
                              color: colors.secondaryContainer,
                              child: Icon(
                                Icons.key_rounded,
                                size: 20,
                                color: colors.onSecondaryContainer,
                              ),
                            ),
                            headline: Text(declares[i].groupName),
                            supportingText: Text(
                              declares[i].groupSecret.isEmpty
                                  ? l10n.aclGroupSecretUnset
                                  : l10n.aclGroupSecretSet,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (declares[i].groupSecret.isNotEmpty)
                                  IconButton(
                                    tooltip: l10n.aclGroupSecretCopy,
                                    onPressed: () =>
                                        _copySecret(context, declares[i]),
                                    icon: const Icon(
                                      Icons.content_copy_rounded,
                                    ),
                                  ),
                                IconButton(
                                  tooltip: l10n.aclEditGroup,
                                  onPressed: () =>
                                      _editGroup(context, i, declares[i]),
                                  icon: const Icon(Icons.edit_outlined),
                                ),
                                IconButton(
                                  tooltip: l10n.aclDeleteGroup,
                                  onPressed: () =>
                                      _deleteGroup(context, i, declares[i]),
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ],
                  );
                },
              ),
              AclGroupMembersSection(controller: controller),
            ],
          ),
        ),
      ),
    );
  }
}
