import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/models.dart';

import '../../../controllers/networks/network_editor_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/card_surface/card_surface.dart';
import 'bookmark_picker/bookmark_picker_dialog.dart';
import '../../../widgets/list_editor/list_editor_segments.dart';

/// Offers the bookmarks that are not peers yet; [sharedOnly] leaves the user's
/// own bookmarks out.
Future<void> pickPeerBookmarks(
  BuildContext context,
  NetworkEditorController controller, {
  required bool sharedOnly,
}) async {
  final picked = await showBookmarkPicker(
    context,
    bookmarks: controller.peerBookmarkOptions(sharedOnly: sharedOnly),
  );
  if (picked == null || picked.isEmpty) return;
  controller.addBookmarks(picked);
}

/// One peer: its name, full connection URL and bookmark toggle.
class PeerRow extends StatelessWidget {
  const PeerRow({super.key, required this.controller, required this.node});

  final NetworkEditorController controller;
  final Node node;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return ListEntrySegment(
      icon: Icons.person_rounded,
      shape: Shapes.c9SidedCookie,
      color: colors.secondaryContainer,
      onColor: colors.onSecondaryContainer,
      headline: node.name,
      supporting: Text(node.url.toString()),
      deleteTooltip: l10n.networkDeletePeer,
      onDelete: () => controller.removePeer(node.name),
      actions: [
        SignalBuilder(
          builder: (context) {
            final saved = controller.bookmarkedNode(node).value;
            return IconButton(
              tooltip: saved
                  ? l10n.peersRemoveBookmark
                  : l10n.peersSaveToBookmarks,
              onPressed: () => controller.toggleBookmark(node),
              icon: Icon(
                saved ? Icons.bookmark_rounded : Icons.bookmark_add_rounded,
              ),
            );
          },
        ),
      ],
    );
  }
}

/// What to do about an empty peer list: browse the bookmarks, or take a
/// bundled shared node.
class MissingPeersNotice extends StatelessWidget {
  const MissingPeersNotice({super.key, required this.controller});

  final NetworkEditorController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final shared = controller.sharedBookmarks;
    return CardSurface(
      color: theme.colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(
              l10n.peersEmptyWarning,
              style: theme.emphasizedTextTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onTertiaryContainer,
              ),
            ),
            if (shared.isEmpty)
              Text(
                l10n.peersEmptyNoPublic,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onTertiaryContainer,
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                M3EButton(
                  style: M3EButtonStyle.text,
                  decoration: M3EButtonDecoration.styleFrom(
                    foregroundColor: theme.colorScheme.onTertiaryContainer,
                  ),
                  onPressed: () =>
                      pickPeerBookmarks(context, controller, sharedOnly: false),
                  child: Text(l10n.peersEmptyBrowse),
                ),
                if (shared.isNotEmpty)
                  M3EButton(
                    style: M3EButtonStyle.text,
                    decoration: M3EButtonDecoration.styleFrom(
                      foregroundColor: theme.colorScheme.onTertiaryContainer,
                    ),
                    onPressed: () => pickPeerBookmarks(
                      context,
                      controller,
                      sharedOnly: true,
                    ),
                    child: Text(l10n.peersEmptyAddPublic),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
