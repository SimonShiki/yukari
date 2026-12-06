import 'package:material_ui/material_ui.dart';

import '../../../l10n/l10n.dart';
import '../../../widgets/restart_bar/restart_bar.dart';

/// Material 3 Expressive horizontal floating toolbar shown when per-app proxy
/// changes require restarting the active Android VPN.
class AppProxyRestartBar extends StatelessWidget {
  const AppProxyRestartBar({
    super.key,
    required this.visible,
    required this.applying,
    required this.onDiscard,
    required this.onSaveAndRestart,
  });

  final bool Function() visible;
  final bool Function() applying;
  final VoidCallback onDiscard;
  final VoidCallback onSaveAndRestart;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return RestartBar(
      toolbarKey: const ValueKey('app-proxy-restart-toolbar'),
      visible: visible,
      applying: applying,
      noticeTooltip: l10n.appProxyRestartNotice,
      label: l10n.appProxyRestartRequired,
      discardLabel: l10n.appProxyDiscard,
      applyLabel: l10n.appProxySaveAndRestart,
      onDiscard: onDiscard,
      onApply: onSaveAndRestart,
    );
  }
}
