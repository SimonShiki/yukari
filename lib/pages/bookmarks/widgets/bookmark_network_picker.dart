import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/bookmarks/bookmarks_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/dialog/confirm_dialog.dart';
import '../../../widgets/form_section/form_segments.dart';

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
          : SingleChildScrollView(
              child: FormSegments(
                isEnabled: (index) => !options[index].contains,
                onTap: (index) => Navigator.of(context).pop(options[index].id),
                children: [
                  for (final option in options)
                    M3EListItem(
                      enabled: !option.contains,
                      leading: const Icon(Icons.hub_rounded),
                      headline: Text(option.name),
                      trailing: option.contains
                          ? Icon(
                              Icons.check_rounded,
                              color: Theme.of(context).colorScheme.primary,
                            )
                          : null,
                    ),
                ],
              ),
            ),
    ),
    actions: [
      M3EButton(
        style: M3EButtonStyle.text,
        onPressed: () => Navigator.of(context).pop(),
        child: Text(context.l10n.commonCancel),
      ),
    ],
  ),
);
