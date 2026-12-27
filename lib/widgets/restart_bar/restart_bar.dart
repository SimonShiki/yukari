import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

/// Material 3 Expressive horizontal floating toolbar shown when pending changes
/// require a restart to take effect.
class RestartBar extends StatelessWidget {
  static const double clearance = 80;

  const RestartBar({
    super.key,
    required this.visible,
    required this.applying,
    required this.noticeTooltip,
    required this.label,
    required this.discardLabel,
    required this.applyLabel,
    required this.onDiscard,
    required this.onApply,
    this.toolbarKey,
  });

  final bool Function() visible;
  final bool Function() applying;
  final String noticeTooltip;
  final String label;
  final String discardLabel;
  final String applyLabel;
  final VoidCallback onDiscard;
  final VoidCallback onApply;
  final Key? toolbarKey;

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      final isVisible = visible();
      final isApplying = applying();
      final theme = Theme.of(context);
      final colors = theme.colorScheme;

      return AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : Durations.medium2,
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
                key: toolbarKey,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: M3EHorizontalFloatingToolbar(
                    expanded: true,
                    tooltip: noticeTooltip,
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
                            label,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                        ),
                        M3EButton(
                          style: M3EButtonStyle.text,
                          decoration: M3EButtonDecoration.styleFrom(
                            foregroundColor: colors.onPrimaryContainer,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: isApplying ? null : onDiscard,
                          child: Text(discardLabel),
                        ),
                        const SizedBox(width: 4),
                        M3EButton(
                          style: M3EButtonStyle.filled,
                          decoration: M3EButtonDecoration.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                          ),
                          onPressed: isApplying ? null : onApply,
                          child: isApplying
                              ? M3ELoadingIndicator(
                                  constraints: const BoxConstraints.tightFor(
                                    width: 16,
                                    height: 16,
                                  ),
                                  color: colors.onPrimary,
                                )
                              : Text(applyLabel),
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

/// Bottom clearance matching [RestartBar] so scrollable content isn't covered.
class RestartBarSpacer extends StatelessWidget {
  const RestartBarSpacer({super.key, required this.visible});

  final bool Function() visible;

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) => visible()
        ? const SizedBox(height: RestartBar.clearance)
        : const SizedBox.shrink(),
  );
}
