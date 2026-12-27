import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/l10n.dart';

/// The bookmarks page's action menu: add, import, and scan a QR code.
class BookmarksFabMenu extends StatelessWidget {
  const BookmarksFabMenu({
    super.key,
    required this.onAdd,
    required this.onImport,
    required this.onScan,
  });

  final VoidCallback onAdd;
  final VoidCallback onImport;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return M3EFabMenu(
      icon: Tooltip(
        message: l10n.bookmarksAddMenu,
        child: const Icon(Icons.add_rounded),
      ),
      closeIcon: Tooltip(
        message: l10n.bookmarksCloseMenu,
        child: const Icon(Icons.close_rounded),
      ),
      items: [
        M3EFabMenuItem(
          icon: const Icon(Icons.add_rounded),
          label: l10n.bookmarksAdd,
          onPressed: onAdd,
        ),
        M3EFabMenuItem(
          icon: const Icon(Icons.file_open_rounded),
          label: l10n.bookmarksImportFile,
          onPressed: onImport,
        ),
        M3EFabMenuItem(
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: l10n.bookmarksScanQr,
          onPressed: onScan,
        ),
      ],
    );
  }
}
