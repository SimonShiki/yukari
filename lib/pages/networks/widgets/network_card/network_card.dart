import 'package:material_ui/material_ui.dart';

import '../../../../l10n/l10n.dart';
import '../../../../utils/design_tokens.dart';
import '../../../../widgets/overflow_text/overflow_text.dart';
import '../../../../widgets/selection/selection_chrome.dart';

import 'package:yukari_core/models/instance.dart';

class NetworkCard extends StatelessWidget {
  const NetworkCard({
    super.key,
    required this.name,
    required this.running,
    required this.status,
    required this.onToggle,
    required this.menuButton,
    this.selecting = false,
    this.selected = false,
    this.errorMessage,
    this.virtualIp,
    this.peerCount,
  });

  final String name;
  final bool running;
  final InstanceStatus status;
  final ValueChanged<bool>? onToggle;
  final Widget menuButton;

  /// Whether its page is selecting, so the row is its name and the check only:
  /// no status badge, no start/stop button, no menu.
  final bool selecting;

  /// Whether this row is part of that selection.
  final bool selected;

  /// Error message reported by EasyTier when the instance failed, or null.
  final String? errorMessage;

  /// Local virtual IPv4 address while running, when reported.
  final String? virtualIp;

  /// Remote peer count while running, when reported.
  final int? peerCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    final status = switch (this.status) {
      InstanceStatus.stopped => l10n.cardStopped,
      InstanceStatus.running => l10n.cardRunning,
      InstanceStatus.starting => l10n.cardStarting,
      InstanceStatus.stopping => l10n.cardStopping,
      InstanceStatus.failed => l10n.cardFailed,
      InstanceStatus.unknown => l10n.cardUnknown,
    };
    final summary = !running || selecting
        ? ''
        : [
            if (virtualIp != null && virtualIp!.isNotEmpty) virtualIp!,
            if (peerCount != null) l10n.networkCardPeers(peerCount!),
          ].join(' · ');
    // Selected rows use secondaryContainer; promote status badges to solid
    // accent or surface tones so they never blend into the selected row.
    final (
      badgeBackground,
      badgeForeground,
    ) = this.status == InstanceStatus.failed
        ? (
            selected ? colors.error : colors.errorContainer,
            selected ? colors.onError : colors.onErrorContainer,
          )
        : running
        ? (
            selected ? colors.primary : colors.primaryContainer,
            selected ? colors.onPrimary : colors.onPrimaryContainer,
          )
        : (
            selected ? colors.surface : colors.surfaceContainerHighest,
            colors.onSurfaceVariant,
          );
    final badge = Badge(
      backgroundColor: badgeBackground,
      textColor: badgeForeground,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      label: Text(status),
    );
    final statusBadge = switch (errorMessage) {
      final error? => Tooltip(message: error, child: badge),
      null => badge,
    };
    final (toggleBackground, toggleForeground) = running
        ? (
            selected ? colors.error : colors.errorContainer,
            selected ? colors.onError : colors.onErrorContainer,
          )
        : selected
        ? (colors.primary, colors.onPrimary)
        : (null, null);
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          tooltip: running ? l10n.cardStop(name) : l10n.cardStart(name),
          isSelected: running,
          onPressed: onToggle == null ? null : () => onToggle!(!running),
          icon: const Icon(Icons.play_arrow_rounded),
          selectedIcon: const Icon(Icons.stop_rounded),
          style: IconButton.styleFrom(
            backgroundColor: toggleBackground,
            foregroundColor: toggleForeground,
          ),
        ),
        menuButton,
      ],
    );
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 2,
            children: [
              OverflowText(name, style: theme.textTheme.titleSmall),
              if (summary.isNotEmpty)
                OverflowText(
                  summary,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontFeatures: tabularFigures,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        if (selecting)
          SelectionCheck(selected: selected)
        else ...[
          statusBadge,
          const SizedBox(width: 8),
          controls,
        ],
      ],
    );
  }
}
