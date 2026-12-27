import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../models/available_update.dart';
import '../dialog/confirm_dialog.dart';
import '../inline_banner/inline_banner.dart';
import 'update_markdown.dart';

/// User choice returned by [showUpdateDialog].
enum UpdateDialogAction { later, download }

/// Shows release notes for [update] and asks whether to open the website.
Future<UpdateDialogAction> showUpdateDialog(
  BuildContext context, {
  required AvailableUpdate update,
  required void Function(Uri url) onOpenLink,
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
                    if (update.changelogIsFallback)
                      InlineBanner(
                        compact: true,
                        icon: Icons.translate_rounded,
                        message: l10n.updateFallbackNotice,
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
            M3EButton(
              style: M3EButtonStyle.text,
              onPressed: () =>
                  Navigator.of(context).pop(UpdateDialogAction.later),
              child: Text(l10n.updateLater),
            ),
            M3EButton(
              style: M3EButtonStyle.filled,
              onPressed: () =>
                  Navigator.of(context).pop(UpdateDialogAction.download),
              child: Text(l10n.updateDownloadOnWebsite),
            ),
          ],
        );
      },
    ) ??
    UpdateDialogAction.later;
