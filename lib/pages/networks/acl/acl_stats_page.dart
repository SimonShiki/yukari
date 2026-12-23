import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/backend/backend.dart';

import '../../../controllers/networks/acl_stats_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/empty_state/empty_state.dart';
import '../../../widgets/foreground_active.dart';
import 'acl_conn_track_section.dart';
import 'acl_stats_chains_section.dart';

/// Read-only runtime ACL observability page showing rule hit counters and
/// active stateful connection tracking.
class AclStatsPage extends StatefulWidget {
  const AclStatsPage({
    super.key,
    required this.id,
    this.backend,
    this.controller,
    this.onEdit,
  });

  final String id;
  final NetworkBackend? backend;
  final AclStatsController? controller;
  final VoidCallback? onEdit;

  @override
  State<AclStatsPage> createState() => _AclStatsPageState();
}

class _AclStatsPageState extends State<AclStatsPage>
    with WidgetsBindingObserver, ForegroundActive<AclStatsPage> {
  late final AclStatsController _controller =
      widget.controller ??
      AclStatsController(id: widget.id, backend: widget.backend);

  @override
  void initState() {
    super.initState();
    startForegroundTracking();
  }

  @override
  void setActive(bool active) => _controller.setActive(active);

  @override
  void dispose() {
    stopForegroundTracking();
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  void _openEditor() {
    Navigator.of(context).pop();
    widget.onEdit?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: SignalBuilder(
          builder: (context) {
            final name = _controller.networkName.value.trim();
            return Text(
              name.isEmpty ? l10n.aclStatsTitle : l10n.aclStatsTitleNamed(name),
            );
          },
        ),
        actions: [
          SignalBuilder(
            builder: (context) => IconButton(
              tooltip: l10n.aclStatsRefresh,
              onPressed:
                  _controller.isRunning.value && !_controller.refreshing.value
                  ? () => _controller.refresh(manual: true)
                  : null,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ),
          if (widget.onEdit != null)
            IconButton(
              tooltip: l10n.commonEdit,
              onPressed: _openEditor,
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: SignalBuilder(
        builder: (context) {
          if (!_controller.isRunning.value) {
            return EmptyState(
              icon: Icons.cloud_off_rounded,
              title: l10n.networkNotRunning,
              message: l10n.networkNotRunningDescription,
            );
          }
          final stats = _controller.stats.value;
          if (_controller.loading.value && stats == null) {
            return const Center(child: M3ELoadingIndicator());
          }
          if (stats == null) {
            if (_controller.errorMessage.value case final error?) {
              return EmptyState(
                icon: Icons.error_outline_rounded,
                title: l10n.aclStatsLoadFailed,
                message: error,
                action: M3EButton(
                  onPressed: () => _controller.refresh(manual: true),
                  style: M3EButtonStyle.tonal,
                  child: Text(l10n.commonRetry),
                ),
              );
            }
            return EmptyState(
              icon: Icons.shield_outlined,
              title: l10n.aclStatsUnavailableTitle,
              message: l10n.aclStatsUnavailableMessage,
            );
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 840),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 28,
                  children: [
                    AclStatsOverviewStrip(controller: _controller),
                    AclStatsChainsSection(
                      acl: _controller.network.value?.acl,
                      stats: stats,
                    ),
                    AclConnTrackSection(controller: _controller),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
