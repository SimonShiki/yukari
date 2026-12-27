import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../utils/design_tokens.dart';
import 'form_segments.dart';

/// A titled group of settings. Its [children] are laid out as the segments of
/// one [FormSegments] container unless [segments] says otherwise.
class FormSection extends StatefulWidget {
  const FormSection({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
    this.description,
    this.banner,
    this.footer,
    this.badge,
    this.onTap,
    this.semanticLabelBuilder,
    this.collapsible = false,
    this.forceExpanded,
    this.segments = true,
  });

  final String title;
  final IconData icon;
  final String? description;
  final List<Widget> children;

  /// Whether the children form the segments of one [FormSegments] container.
  ///
  /// When false they are a plain stretched column, for content that brings its
  /// own surface; [onTap] and [semanticLabelBuilder] then do not apply.
  final bool segments;

  /// Shown between the title and the segments, such as a warning about the
  /// section's current state.
  final Widget? banner;

  /// Shown under the segments, such as an add button.
  final Widget? footer;

  /// Optional badge rendered beside the header title and chevron.
  final Widget? badge;

  /// Makes every segment tappable, as for list entries.
  final void Function(int index)? onTap;
  final String Function(int index)? semanticLabelBuilder;

  /// Starts collapsed, for settings few users need; tapping the title
  /// toggles it.
  final bool collapsible;

  /// When non-null, overrides the local collapsed state (e.g. during search).
  final bool? forceExpanded;

  @override
  State<FormSection> createState() => _FormSectionState();
}

class _FormSectionState extends State<FormSection> {
  late bool _expanded = !widget.collapsible;

  bool get _isExpanded => widget.forceExpanded ?? _expanded;

  Widget _title(ThemeData theme) {
    final colors = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(widget.icon, size: 20, color: colors.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                style: theme.emphasizedTextTheme.titleSmall?.copyWith(
                  color: colors.primary,
                ),
              ),
              if (widget.description case final description?)
                Text(
                  description,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final expanded = _isExpanded;
    final interactiveCollapse =
        widget.collapsible && widget.forceExpanded == null;

    Widget header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        spacing: 8,
        children: [
          Expanded(child: _title(theme)),
          ?widget.badge,
          // Centered on the whole header, not just its title line.
          if (widget.collapsible)
            AnimatedRotation(
              turns: expanded ? 0.5 : 0,
              duration: disableAnimations ? Duration.zero : Durations.medium2,
              curve: Easing.emphasizedDecelerate,
              child: Icon(
                Icons.expand_more_rounded,
                color: colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
    if (interactiveCollapse) {
      header = Semantics(
        button: true,
        expanded: expanded,
        child: InkWell(
          borderRadius: const BorderRadius.all(
            Radius.circular(AppRadii.medium),
          ),
          onTap: () => setState(() => _expanded = !_expanded),
          // Even padding keeps the indicator centered in the tap target.
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: header,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        if (widget.banner case final banner?)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: banner),
        AnimatedSize(
          duration: disableAnimations ? Duration.zero : Durations.medium4,
          curve: Easing.emphasizedDecelerate,
          alignment: Alignment.topCenter,
          // Hidden fields stay mounted, so their input and errors still count
          // when the form validates.
          child: Visibility(
            visible: expanded,
            maintainState: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                widget.segments
                    ? FormSegments(
                        onTap: widget.onTap,
                        semanticLabelBuilder: widget.semanticLabelBuilder,
                        children: widget.children,
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: widget.children,
                      ),
                if (widget.footer case final footer?) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: footer,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
