import 'package:material_ui/material_ui.dart';

import '../../utils/design_tokens.dart';

/// Semantic tone for an [InlineBanner].
enum InlineBannerTone { neutral, warning, error }

/// Material 3 tonal inline banner replacing deprecated MD2 `MaterialBanner`
/// and ad-hoc notice boxes across pages and dialogs.
class InlineBanner extends StatelessWidget {
  const InlineBanner({
    super.key,
    required this.message,
    this.tone = InlineBannerTone.neutral,
    this.icon,
    this.action,
    this.onDismiss,
    this.dismissTooltip,
    this.margin = EdgeInsets.zero,
    this.compact = false,
  });

  final String message;
  final InlineBannerTone tone;
  final IconData? icon;
  final Widget? action;
  final VoidCallback? onDismiss;
  final String? dismissTooltip;
  final EdgeInsetsGeometry margin;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (background, foreground, iconColor) = switch (tone) {
      InlineBannerTone.neutral => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
        scheme.onSurfaceVariant,
      ),
      InlineBannerTone.warning => (
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      InlineBannerTone.error => (
        scheme.errorContainer,
        scheme.onErrorContainer,
        scheme.onErrorContainer,
      ),
    };
    final textStyle =
        (compact ? theme.textTheme.bodySmall : theme.textTheme.bodyMedium)
            ?.copyWith(color: foreground);

    return Padding(
      padding: margin,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(
          compact ? AppRadii.medium : AppRadii.large,
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: compact
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            spacing: compact ? 8 : 12,
            children: [
              if (icon case final bannerIcon?)
                Icon(bannerIcon, size: compact ? 18 : 20, color: iconColor),
              Expanded(child: Text(message, style: textStyle)),
              ?action,
              if (onDismiss case final dismiss?)
                IconButton(
                  tooltip: dismissTooltip,
                  onPressed: dismiss,
                  icon: Icon(Icons.close_rounded, color: foreground),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
