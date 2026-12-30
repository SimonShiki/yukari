import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../controllers/networks/acl_editor_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/context_menu/m3e_menu_anchor.dart';

/// AppBar overflow menu for [AclEditorPage] subscribing only to `hasAcl`.
class AclEditorMenu extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SignalBuilder(
      builder: (context) {
        final hasAcl = controller.hasAcl.value;
        return M3EMenuAnchor(
          groups: [
            [
              M3EMenuAction(
                icon: Icons.auto_awesome_outlined,
                label: l10n.aclMenuFromTemplate,
                onPressed: onPickTemplate,
              ),
              M3EMenuAction(
                icon: Icons.download_rounded,
                label: l10n.aclMenuImport,
                onPressed: onImport,
              ),
            ],
            [
              M3EMenuAction(
                icon: Icons.upload_file_rounded,
                label: l10n.aclMenuExportToml,
                onPressed: hasAcl
                    ? () => controller.exportToml(networkName)
                    : null,
              ),
              M3EMenuAction(
                icon: Icons.data_object_rounded,
                label: l10n.aclMenuExportJson,
                onPressed: hasAcl
                    ? () => controller.exportJson(networkName)
                    : null,
              ),
            ],
            if (hasAcl)
              [
                M3EMenuAction(
                  icon: Icons.delete_outline_rounded,
                  label: l10n.aclMenuClear,
                  destructive: true,
                  onPressed: onClear,
                ),
              ],
          ],
          childBuilder: (context, menu) => IconButton(
            tooltip: l10n.cardMoreOptions(title),
            onPressed: menu.toggleFromAnchor,
            icon: const Icon(Icons.more_vert_rounded),
          ),
        );
      },
    );
  }
}
