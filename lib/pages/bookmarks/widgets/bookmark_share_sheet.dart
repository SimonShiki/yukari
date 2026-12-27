import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/l10n.dart';
import '../../../widgets/form_section/form_segments.dart';

import 'package:yukari_core/models/bookmark.dart';

/// The ways [bookmark] can be shared or exported.
///
/// Every row closes the sheet before running its action, so the outcome is not
/// reported behind an open sheet.
Future<void> showBookmarkShareSheet(
  BuildContext context, {
  required Bookmark bookmark,
  required VoidCallback onShowQr,
  required VoidCallback onCopyAddress,
  required VoidCallback onExportJson,
}) => showM3EModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (sheetContext) {
    final l10n = sheetContext.l10n;
    final channels = [
      (
        icon: Icons.qr_code_2_rounded,
        title: l10n.bookmarksShowQr,
        subtitle: l10n.bookmarksShowQrSubtitle,
        onTap: onShowQr,
      ),
      (
        icon: Icons.content_copy_rounded,
        title: l10n.bookmarksCopyAddress,
        subtitle: bookmark.address,
        onTap: onCopyAddress,
      ),
      (
        icon: Icons.file_download_rounded,
        title: l10n.bookmarksExportJson,
        subtitle: l10n.bookmarksExportJsonSubtitle,
        onTap: onExportJson,
      ),
    ];
    return M3EBottomSheet(
      title: Text(
        l10n.bookmarksShareTitle(bookmark.displayName),
        style: Theme.of(sheetContext).textTheme.titleMedium,
      ),
      child: SingleChildScrollView(
        child: FormSegments(
          onTap: (index) {
            Navigator.of(sheetContext).pop();
            channels[index].onTap();
          },
          children: [
            for (final channel in channels)
              M3EListItem(
                leading: Icon(channel.icon),
                headline: Text(channel.title),
                supportingText: Text(channel.subtitle),
              ),
          ],
        ),
      ),
    );
  },
);
