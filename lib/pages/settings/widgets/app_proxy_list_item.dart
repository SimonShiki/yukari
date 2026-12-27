import 'dart:typed_data';

import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yukari_core/models/models.dart';

import '../../../models/installed_app.dart';
import '../../../utils/design_tokens.dart';

/// One row in the installed apps picker: app icon, display name, package name,
/// and a trailing mode-appropriate indicator when selected.
class AppProxyListItem extends StatefulWidget {
  const AppProxyListItem({
    super.key,
    required this.app,
    required this.mode,
    required this.selected,
    required this.cachedIcon,
    required this.loadIcon,
  });

  final InstalledApp app;
  final AppProxyMode mode;
  final bool selected;
  final Uint8List? Function(String packageName) cachedIcon;
  final Future<Uint8List?> Function(String packageName) loadIcon;

  @override
  State<AppProxyListItem> createState() => _AppProxyListItemState();
}

class _AppProxyListItemState extends State<AppProxyListItem> {
  Uint8List? _icon;

  @override
  void initState() {
    super.initState();
    _resolveIcon();
  }

  @override
  void didUpdateWidget(covariant AppProxyListItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.app.packageName != widget.app.packageName) {
      _resolveIcon();
    }
  }

  void _resolveIcon() {
    final pkg = widget.app.packageName;
    final cached = widget.cachedIcon(pkg);
    _icon = cached;
    if (cached != null) return;
    widget.loadIcon(pkg).then((bytes) {
      if (!mounted || widget.app.packageName != pkg || bytes == null) return;
      setState(() => _icon = bytes);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final leading = SizedBox.square(
      dimension: 40,
      child: _icon != null
          ? ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.medium),
              child: Image.memory(
                _icon!,
                width: 40,
                height: 40,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              ),
            )
          : DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppRadii.medium),
              ),
              child: Icon(
                Icons.android_rounded,
                size: 22,
                color: colors.onSurfaceVariant,
              ),
            ),
    );

    final Widget? trailing = !widget.selected
        ? null
        : widget.mode == AppProxyMode.allow
        ? Icon(Icons.check_circle_rounded, color: colors.onSecondaryContainer)
        : Icon(Icons.block_rounded, color: colors.onErrorContainer);

    return M3EListItem(
      leading: leading,
      headline: Text(widget.app.name),
      supportingText: Text(widget.app.packageName),
      trailing: trailing,
    );
  }
}
