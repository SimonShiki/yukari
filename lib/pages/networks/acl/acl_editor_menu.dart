import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../controllers/networks/acl_editor_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/context_menu/m3e_menu_anchor.dart';

/// AppBar overflow menu for [AclEditorPage] subscribing only to `hasAcl`.
class AclEditorMenu extends StatefulWidget {
  const AclEditorMenu({
    super.key,
    required this.controller,
    required this.title,
    required this.networkName,
    required this.onPickTemplate,
    required this.onImport,
    required this.onClear,
  });

  final AclEditorController controller;
  final String title;
  final String networkName;
  final VoidCallback onPickTemplate;
  final VoidCallback onImport;
  final VoidCallback onClear;

  @override
  State<AclEditorMenu> createState() => _AclEditorMenuState();
}

class _AclEditorMenuState extends State<AclEditorMenu> {
  final _menuButtonKey = GlobalKey();

  void _openMenu(M3EMenuAnchorController menu) {
    if (menu.isOpen) return menu.close();
    final box = _menuButtonKey.currentContext!.findRenderObject() as RenderBox;
    menu.openAt(box.localToGlobal(Offset.zero) & box.size);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SignalBuilder(
      builder: (context) {
        final hasAcl = widget.controller.hasAcl.value;
        return M3EMenuAnchor(
          groups: [
            [
              M3EMenuAction(
                icon: Icons.auto_awesome_outlined,
                label: l10n.aclMenuFromTemplate,
                onPressed: widget.onPickTemplate,
              ),
              M3EMenuAction(
                icon: Icons.download_rounded,
                label: l10n.aclMenuImport,
                onPressed: widget.onImport,
              ),
            ],
            [
              M3EMenuAction(
                icon: Icons.upload_file_rounded,
                label: l10n.aclMenuExportToml,
                onPressed: hasAcl
                    ? () => widget.controller.exportToml(widget.networkName)
                    : null,
              ),
              M3EMenuAction(
                icon: Icons.data_object_rounded,
                label: l10n.aclMenuExportJson,
                onPressed: hasAcl
                    ? () => widget.controller.exportJson(widget.networkName)
                    : null,
              ),
            ],
            if (hasAcl)
              [
                M3EMenuAction(
                  icon: Icons.delete_outline_rounded,
                  label: l10n.aclMenuClear,
                  destructive: true,
                  onPressed: widget.onClear,
                ),
              ],
          ],
          childBuilder: (context, menu) => IconButton(
            key: _menuButtonKey,
            tooltip: l10n.cardMoreOptions(widget.title),
            onPressed: () => _openMenu(menu),
            icon: const Icon(Icons.more_vert_rounded),
          ),
        );
      },
    );
  }
}
