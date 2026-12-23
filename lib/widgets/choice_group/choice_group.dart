import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';

import '../connected_gap.dart';

/// Connected toggle button group displaying equal-width mutually exclusive
/// choices. [selectedIndex] is a plain value so callers bind their own signals.
class ChoiceGroup extends StatelessWidget {
  const ChoiceGroup({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    required this.semanticLabel,
    this.enabled = true,
  });

  /// The choice labels, in the order the setting's values are indexed.
  final List<String> labels;

  /// Which choice is current.
  final int selectedIndex;

  /// Called with the index of the choice the user picked.
  final ValueChanged<int> onSelected;

  /// What the group chooses, for a screen reader.
  final String semanticLabel;

  /// Whether the choices can be interacted with.
  final bool enabled;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final segment =
          (constraints.maxWidth - (labels.length - 1) * connectedGap) /
          labels.length;
      return M3EToggleButtonGroup(
        type: M3EButtonGroupType.connected,
        size: M3EButtonSize.sm,
        semanticLabel: semanticLabel,
        selectedIndex: selectedIndex,
        onSelectedIndexChanged: (index) {
          if (index != null) onSelected(index);
        },
        actions: [
          for (final label in labels)
            M3EToggleButtonGroupAction(
              label: Text(label),
              width: segment,
              enabled: enabled,
            ),
        ],
      );
    },
  );
}
