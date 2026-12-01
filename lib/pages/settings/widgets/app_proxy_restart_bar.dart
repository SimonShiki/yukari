import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../l10n/l10n.dart';

/// Material 3 Expressive horizontal floating toolbar shown when per-app proxy
/// changes require restarting the active Android VPN.
class AppProxyRestartBar extends StatelessWidget {
  const AppProxyRestartBar({
    super.key,
    required this.visible,
    required this.applying,
    required this.onDiscard,
    required this.onSaveAndRestart,
  });

  final bool Function() visible;
  final bool Function() applying;
  final VoidCallback onDiscard;
  final VoidCallback onSaveAndRestart;

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      final isVisible = visible();
      final isApplying = applying();
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final l10n = context.l10n;

      return AnimatedSwitcher(
        duration: Durations.medium2,
        switchInCurve: Easing.emphasizedDecelerate,
        switchOutCurve: Easing.emphasizedAccelerate,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.9, end: 1).animate(animation),
            child: child,
          ),
        ),
        child: isVisible
            ? Padding(
                key: const ValueKey('app-proxy-restart-toolbar'),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: M3EHorizontalFloatingToolbar(
                    expanded: true,
                    tooltip: l10n.appProxyRestartNotice,
                    decoration: M3EFloatingToolbarDecoration(
                      colors: M3EFloatingToolbarDefaults.vibrantColors(context),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                    ),
                    content: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 12, right: 4),
                          child: Text(
                            l10n.appProxyRestartRequired,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: colors.onPrimaryContainer,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: isApplying ? null : onDiscard,
                          child: Text(l10n.appProxyDiscard),
                        ),
                        const SizedBox(width: 4),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                          ),
                          onPressed: isApplying ? null : onSaveAndRestart,
                          child: isApplying
                              ? SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: colors.onPrimary,
                                  ),
                                )
                              : Text(l10n.appProxySaveAndRestart),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : const SizedBox.shrink(),
      );
    },
  );
}
