import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../utils/design_tokens.dart';

const _outerRadius = Radius.circular(AppRadii.segmentOuter);
const _innerRadius = Radius.circular(AppRadii.extraSmall);
const _pressedRadius = BorderRadius.all(Radius.circular(AppRadii.large));

/// Expressive segmented container: [children] share one rounded group, with
/// large outer and small inner corners.
///
/// Unlike M3ESegmentedColumn, whose focus ring remounts its child, it keeps
/// focused text fields and buttons alive. Child ink wells can call
/// [notifyPressed] so internally handled rows share the same corner morph.
class FormSegments extends StatelessWidget {
  const FormSegments({
    super.key,
    required this.children,
    this.onTap,
    this.semanticLabelBuilder,
    this.isEnabled,
  });

  final List<Widget> children;

  /// Makes every enabled segment tappable, as for list entries.
  final void Function(int index)? onTap;
  final String Function(int index)? semanticLabelBuilder;

  /// Optional per-index predicate disabling tap and button semantics.
  final bool Function(int index)? isEnabled;

  /// Reports highlight state from an inner [InkWell] to its enclosing segment.
  static void notifyPressed(BuildContext context, bool pressed) {
    context
        .getInheritedWidgetOfExactType<_SegmentPressScope>()
        ?.onPressedChanged(pressed);
  }

  @override
  Widget build(BuildContext context) {
    final last = children.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 2,
      children: [
        for (final (i, child) in children.indexed)
          _Segment(
            // Keyed children keep their state when others come and go without
            // colliding with the child's own key in finders.
            key: child.key == null ? null : ValueKey(('_segment', child.key)),
            radius: BorderRadius.vertical(
              top: i == 0 ? _outerRadius : _innerRadius,
              bottom: i == last ? _outerRadius : _innerRadius,
            ),
            onTap: onTap == null || (isEnabled != null && !isEnabled!(i))
                ? null
                : () => onTap!(i),
            semanticLabel: semanticLabelBuilder?.call(i),
            child: child,
          ),
      ],
    );
  }
}

class _SegmentPressScope extends InheritedWidget {
  const _SegmentPressScope({
    required this.onPressedChanged,
    required super.child,
  });

  final ValueChanged<bool> onPressedChanged;

  @override
  bool updateShouldNotify(_SegmentPressScope oldWidget) =>
      oldWidget.onPressedChanged != onPressedChanged;
}

class _Segment extends StatefulWidget {
  const _Segment({
    super.key,
    required this.radius,
    required this.child,
    this.onTap,
    this.semanticLabel,
  });

  final BorderRadius radius;
  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  State<_Segment> createState() => _SegmentState();
}

class _SegmentState extends State<_Segment> {
  bool _pressed = false;

  void _setPressed(bool pressed) {
    if (!mounted || _pressed == pressed) return;
    setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Durations.short4;
    final content = _SegmentPressScope(
      onPressedChanged: _setPressed,
      child: widget.onTap == null
          ? widget.child
          : InkWell(
              onTap: widget.onTap,
              onHighlightChanged: _setPressed,
              child: widget.child,
            ),
    );
    return Semantics(
      label: widget.semanticLabel,
      button: widget.onTap != null,
      child: TweenAnimationBuilder(
        tween: BorderRadiusTween(
          end: _pressed ? _pressedRadius : widget.radius,
        ),
        duration: duration,
        curve: Easing.emphasizedDecelerate,
        builder: (context, radius, child) => Material(
          color: Theme.of(context).colorScheme.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: radius!),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
        child: content,
      ),
    );
  }
}

/// Pads a form field inside a segment.
class FieldSegment extends StatelessWidget {
  const FieldSegment({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: child);
}

/// A segment that toggles a setting from anywhere on its row.
class SwitchSegment extends StatelessWidget {
  const SwitchSegment({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// Whether the setting can move at all; a disabled row shows no thumb
  /// response and swallows taps.
  final bool enabled;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: InkWell(
      onTap: enabled ? () => onChanged(!value) : null,
      onHighlightChanged: enabled
          ? (pressed) => FormSegments.notifyPressed(context, pressed)
          : null,
      child: M3EListItem(
        leading: Icon(icon),
        headline: Text(title),
        supportingText: Text(subtitle),
        trailing: Switch(value: value, onChanged: enabled ? onChanged : null),
      ),
    ),
  );
}
