import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../../widgets/card_surface/card_surface.dart';

/// One dashboard tile: a shaped icon and title, an optional trailing action,
/// and the card's value below them.
class DashboardCard extends StatelessWidget {
  const DashboardCard({
    super.key,
    required this.shape,
    required this.icon,
    required this.title,
    required this.child,
    this.trailing,
    this.onTap,
  });

  final Shapes shape;
  final IconData icon;
  final String title;
  final Widget child;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// The height every card header reserves for its trailing action (48dp for
  /// MD3 minimum touch target).
  static const double trailingSlot = 48;

  /// The gap between a card's value and its supporting line, which the value
  /// and its [DashboardSkeleton] must share to keep one card height.
  static const double lineGap = 4;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CardSurface(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top 8dp + centered 32dp icon inside 48dp slot = 16dp visual top
          // margin, matching the 16dp bottom margin while preserving a full
          // 48x48dp touch target for header icon actions.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
            child: Row(
              spacing: 10,
              children: [
                M3EContainer(
                  shape,
                  width: 32,
                  height: 32,
                  color: theme.colorScheme.secondaryContainer,
                  child: Icon(
                    icon,
                    size: 18,
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                ),
                Expanded(
                  child: Text(
                    title,
                    style: theme.emphasizedTextTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SizedBox(
                  width: trailingSlot,
                  height: trailingSlot,
                  child: trailing,
                ),
              ],
            ),
          ),
          // 8dp below the centered 32dp icon + 4dp gap = 12dp visual spacing.
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// The small icon action a dashboard card shows in its header.
class DashboardAction extends StatelessWidget {
  const DashboardAction({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: Icon(icon, size: 18),
    tooltip: tooltip,
    onPressed: onPressed,
    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
  );
}
