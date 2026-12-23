import 'package:material_ui/material_ui.dart';

import '../../utils/acl_groups.dart';

/// Multiline group name input with optional candidate chips from declared ACL groups.
class AclGroupPicker extends StatelessWidget {
  const AclGroupPicker({
    super.key,
    required this.controller,
    required this.label,
    this.suggestedGroups = const [],
    this.helper,
    this.hint = 'guest',
    this.maxLines = 3,
    this.minLines = 1,
    this.onChanged,
  });

  final TextEditingController controller;
  final List<String> suggestedGroups;
  final String label;
  final String? helper;
  final String hint;
  final int maxLines;
  final int minLines;
  final ValueChanged<String>? onChanged;

  void _toggleGroup(String group, bool selected) {
    final current = parseAclTokens(controller.text);
    final next = selected
        ? [if (!current.contains(group)) ...current, group]
        : [
            for (final item in current)
              if (item != group) item,
          ];
    final updated = next.join('\n');
    controller.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: updated.length),
    );
    onChanged?.call(updated);
  }

  @override
  Widget build(BuildContext context) {
    final field = TextFormField(
      controller: controller,
      maxLines: maxLines,
      minLines: minLines,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        border: const OutlineInputBorder(),
      ),
      onChanged: onChanged,
    );
    if (suggestedGroups.isEmpty) return field;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final selectedSet = parseAclTokens(value.text).toSet();
            return Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final group in suggestedGroups)
                  FilterChip(
                    label: Text(group),
                    selected: selectedSet.contains(group),
                    onSelected: (selected) => _toggleGroup(group, selected),
                  ),
              ],
            );
          },
        ),
        field,
      ],
    );
  }
}
