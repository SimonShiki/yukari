import 'package:material_ui/material_ui.dart';

import '../../../controllers/bookmarks/bookmarks_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/dialog/confirm_dialog.dart';

/// Asks which network to add the node to; null when dismissed.
///
/// A network that already has the node is disabled and checked.
Future<String?> showBookmarkNetworkPicker(
  BuildContext context, {
  required List<BookmarkNetworkOption> options,
}) => showDialog<String>(
  context: context,
  useRootNavigator: false,
  builder: (context) => AlertDialog(
    title: Text(context.l10n.bookmarksAddToNetworkTitle),
    content: SizedBox(
      width: dialogContentWidth(context),
      child: options.isEmpty
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text(
                  context.l10n.bookmarksNoNetworks,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  context.l10n.bookmarksNoNetworksDescription,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            )
          : ListView(
              shrinkWrap: true,
              children: [
                for (final option in options)
                  ListTile(
                    leading: const Icon(Icons.hub_outlined),
                    title: Text(option.name),
                    enabled: !option.contains,
                    trailing: option.contains
                        ? Icon(
                            Icons.check,
                            color: Theme.of(context).colorScheme.primary,
                          )
                        : null,
                    onTap: option.contains
                        ? null
                        : () => Navigator.of(context).pop(option.id),
                  ),
              ],
            ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(context.l10n.commonCancel),
      ),
    ],
  ),
);
