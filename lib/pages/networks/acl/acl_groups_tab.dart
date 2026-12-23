import 'package:flutter/services.dart';
import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/acl.dart';

import '../../../controllers/networks/acl_editor_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/form_section/form_section.dart';
import '../../../widgets/list_editor/list_editor_segments.dart';
import 'acl_group_dialog.dart';

/// Groups tab of [AclEditorPage]: declared group identities and local members.
class AclGroupsTab extends StatefulWidget {
  const AclGroupsTab({super.key, required this.controller});

  final AclEditorController controller;

  @override
  State<AclGroupsTab> createState() => _AclGroupsTabState();
}

class _AclGroupsTabState extends State<AclGroupsTab> {
  final _customMember = TextEditingController();

  @override
  void dispose() {
    _customMember.dispose();
    super.dispose();
  }

  void _addCustomMember() {
    final name = _customMember.text.trim();
    if (name.isEmpty) return;
    widget.controller.addMember(name);
    _customMember.clear();
  }

  Future<void> _editGroup(int index, AclGroupIdentity group) async {
    final existing = [
      for (var i = 0; i < widget.controller.declares.peek().length; i++)
        if (i != index) widget.controller.declares.peek()[i].groupName.trim(),
    ];
    final updated = await showAclGroupDialog(
      context,
      group: group,
      existingNames: existing,
      onGenerateSecret: widget.controller.generateGroupSecret,
    );
    if (updated != null) widget.controller.updateGroup(index, updated);
  }

  Future<void> _copySecret(AclGroupIdentity group) async {
    if (group.groupSecret.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: group.groupSecret));
    if (!mounted) return;
    widget.controller.showMessage?.call(context.l10n.aclGroupSecretCopied);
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
                  final declares = widget.controller.declares.value;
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
                                    onPressed: () => _copySecret(declares[i]),
                                    icon: const Icon(
                                      Icons.content_copy_rounded,
                                    ),
                                  ),
                                IconButton(
                                  tooltip: l10n.aclEditGroup,
                                  onPressed: () => _editGroup(i, declares[i]),
                                  icon: const Icon(Icons.edit_outlined),
                                ),
                                IconButton(
                                  tooltip: l10n.aclDeleteGroup,
                                  onPressed: () =>
                                      widget.controller.removeGroup(i),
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
              SignalBuilder(
                builder: (context) {
                  final declaredNames =
                      widget.controller.declaredGroupNames.value;
                  final members = widget.controller.members.value;
                  final memberSet = members.toSet();
                  final customMembers = [
                    for (final m in members)
                      if (!declaredNames.contains(m)) m,
                  ];
                  return FormSection(
                    title: l10n.aclGroupsMembersTitle,
                    icon: Icons.badge_outlined,
                    description: l10n.aclGroupsMembersDescription,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 12,
                          children: [
                            if (declaredNames.isEmpty && customMembers.isEmpty)
                              Text(
                                l10n.aclGroupsMembersEmpty,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: colors.onSurfaceVariant),
                              )
                            else
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final name in declaredNames)
                                    FilterChip(
                                      label: Text(name),
                                      selected: memberSet.contains(name),
                                      onSelected: (selected) => widget
                                          .controller
                                          .toggleMember(name, selected),
                                    ),
                                  for (final name in customMembers)
                                    InputChip(
                                      label: Text(name),
                                      onDeleted: () =>
                                          widget.controller.removeMember(name),
                                    ),
                                ],
                              ),
                            Row(
                              spacing: 8,
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _customMember,
                                    decoration: InputDecoration(
                                      hintText: l10n.aclGroupsMembersCustomHint,
                                      border: const OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                    onSubmitted: (_) => _addCustomMember(),
                                  ),
                                ),
                                M3EButton(
                                  onPressed: _addCustomMember,
                                  style: M3EButtonStyle.tonal,
                                  child: Text(l10n.aclGroupsAddMember),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
