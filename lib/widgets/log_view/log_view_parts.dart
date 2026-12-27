import 'package:flutter/foundation.dart';
import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';

/// Shared monospace text style for log details across network and runtime logs.
const logMonospaceStyle = TextStyle(
  fontFamily: 'monospace',
  fontFamilyFallback: ['Consolas', 'Menlo'],
);

/// Formats [time] as local `HH:mm:ss.SSS`, or `--:--:--` when null.
String formatLogClock(DateTime? time) {
  if (time == null) return '--:--:--';
  final local = time.toLocal();
  String two(int value) => '$value'.padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}'
      '.${'${local.millisecond}'.padLeft(3, '0')}';
}

/// Animated small FAB that scrolls a log view back to the newest entry.
class BackToTopFab extends StatelessWidget {
  const BackToTopFab({
    super.key,
    required this.visible,
    required this.tooltip,
    required this.onPressed,
  });

  final ValueListenable<bool> visible;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: visible,
    builder: (context, show, child) => AnimatedScale(
      scale: show ? 1 : 0,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : Durations.medium2,
      curve: show ? Easing.emphasizedDecelerate : Easing.emphasizedAccelerate,
      child: IgnorePointer(ignoring: !show, child: child),
    ),
    child: M3EFab(
      size: M3EFabSize.small,
      color: M3EFabColor.secondary,
      tooltip: tooltip,
      onPressed: onPressed,
      icon: const Icon(Icons.arrow_upward_rounded),
    ),
  );
}
