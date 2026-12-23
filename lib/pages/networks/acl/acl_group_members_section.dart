import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../controllers/networks/acl_editor_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/form_section/form_section.dart';

/// Local group membership section of [AclGroupsTab].
class AclGroupMembersSection extends StatefulWidget {
  const AclGroupMembersSection({super.key, required this.controller});

  final AclEditorController controller;

  @override
  State<AclGroupMembersSection> createState() => _AclGroupMembersSectionState();
}

class _AclGroupMembersSectionState extends State<AclGroupMembersSection> {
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return SignalBuilder(
      builder: (context) {
        final declaredNames = widget.controller.declaredGroupNames.value;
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
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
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
                            onSelected: (selected) =>
                                widget.controller.toggleMember(name, selected),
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
    );
  }
}
