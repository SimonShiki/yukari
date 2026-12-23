import 'package:material_ui/material_ui.dart';

import '../../../../models/peer_card_data.dart';

/// A pill tag showing one peer or credential property with a tap tooltip.
class PeerTagChip extends StatelessWidget {
  const PeerTagChip({super.key, required this.tag});

  final PeerTag tag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (background, foreground) = switch (tag.tone) {
      PeerTagTone.positive => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      PeerTagTone.caution => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      PeerTagTone.neutral ||
      null => (colors.surfaceContainerHighest, colors.onSurfaceVariant),
    };
    // Tapping also shows the explanation, so it is reachable on touch.
    return Tooltip(
      message: tag.description,
      triggerMode: TooltipTriggerMode.tap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 2, 8, 2),
        decoration: ShapeDecoration(
          color: background,
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(tag.icon, size: 14, color: foreground),
            Text(
              tag.label,
              style: theme.textTheme.labelSmall?.copyWith(color: foreground),
            ),
          ],
        ),
      ),
    );
  }
}
