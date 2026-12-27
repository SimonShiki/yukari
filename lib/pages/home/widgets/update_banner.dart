import 'dart:async';

import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../controllers/home/home_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../models/available_update.dart';
import '../../../signals/locale.dart';
import '../../../widgets/card_surface/card_surface.dart';
import '../../../widgets/snackbar/app_snackbar.dart';
import '../../../widgets/update_dialog/update_dialog.dart';

/// Compact single-line banner shown above the status card when a newer stable
/// release is known. Never pops a dialog automatically; tapping opens the
/// release notes and website link.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key, required this.controller});

  final HomeController controller;

  Future<void> _openDialog(BuildContext context, AvailableUpdate update) async {
    final action = await showUpdateDialog(
      context,
      update: update,
      onOpenLink: (url) => unawaited(_launchWebsiteLink(context, url)),
    );
    switch (action) {
      case UpdateDialogAction.download:
        if (!context.mounted) return;
        await _launchWebsiteLink(context, update.pageUrlFor(appLocale.value));
      case UpdateDialogAction.later:
        controller.dismissUpdate(update.version);
    }
  }

  Future<void> _launchWebsiteLink(BuildContext context, Uri url) async {
    final ok = await controller.openUpdateUrl(url);
    if (!ok && context.mounted) {
      showAppSnackBar(context, context.l10n.aboutOpenFailed(url.toString()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(
      builder: (context) {
        final update = controller.pendingUpdate.value;
        if (update == null) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final l10n = context.l10n;

        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: CardSurface(
            color: scheme.tertiaryContainer,
            onTap: () => unawaited(_openDialog(context, update)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              child: Row(
                spacing: 12,
                children: [
                  Icon(
                    Icons.system_update_rounded,
                    color: scheme.onTertiaryContainer,
                  ),
                  Expanded(
                    child: Text(
                      l10n.updateBannerTitle(update.version),
                      style: theme.emphasizedTextTheme.bodyMedium?.copyWith(
                        color: scheme.onTertiaryContainer,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.updateBannerDismiss,
                    onPressed: () => controller.dismissUpdate(update.version),
                    icon: Icon(
                      Icons.close_rounded,
                      color: scheme.onTertiaryContainer,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
