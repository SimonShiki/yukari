import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../models/available_update.dart';
import '../dialog/confirm_dialog.dart';
import 'update_markdown.dart';

/// User choice returned by [showUpdateDialog].
enum UpdateDialogAction { later, download }

/// Shows release notes for [update] and asks whether to open the website.
Future<UpdateDialogAction> showUpdateDialog(
  BuildContext context, {
  required AvailableUpdate update,
  required void Function(Uri url) onOpenLink,
  String? channelNotice,
}) async =>
    await showDialog<UpdateDialogAction>(
      context: context,
      useRootNavigator: false,
      builder: (context) {
        final l10n = context.l10n;
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final notes = update.changelogMarkdown;
        return AlertDialog(
          icon: Icon(Icons.system_update_rounded, color: scheme.primary),
          title: Text(l10n.updateDialogTitle(update.version)),
          content: SizedBox(
            width: dialogContentWidth(context),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 380),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 10,
                  children: [
                    if (channelNotice != null)
                      _NoticeBox(
                        color: scheme.secondaryContainer,
                        foreground: scheme.onSecondaryContainer,
                        icon: Icons.info_outline_rounded,
                        text: channelNotice,
                      ),
                    if (update.changelogIsFallback)
                      _NoticeBox(
                        color: scheme.surfaceContainerHighest,
                        foreground: scheme.onSurfaceVariant,
                        icon: Icons.translate_rounded,
                        text: l10n.updateFallbackNotice,
                      ),
                    if (notes != null && notes.isNotEmpty)
                      UpdateMarkdown(markdown: notes, onOpenLink: onOpenLink)
                    else
                      Text(
                        l10n.updateNoNotes,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.of(context).pop(UpdateDialogAction.later),
              child: Text(l10n.updateLater),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(UpdateDialogAction.download),
              child: Text(l10n.updateDownloadOnWebsite),
            ),
          ],
        );
      },
    ) ??
    UpdateDialogAction.later;

class _NoticeBox extends StatelessWidget {
  const _NoticeBox({
    required this.color,
    required this.foreground,
    required this.icon,
    required this.text,
  });

  final Color color;
  final Color foreground;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Icon(icon, size: 18, color: foreground),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: foreground),
          ),
        ),
      ],
    ),
  );
}
