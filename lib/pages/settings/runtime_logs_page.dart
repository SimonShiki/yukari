import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/models.dart';

import '../../controllers/settings/runtime_logs_controller.dart';
import '../../l10n/l10n.dart';
import '../../widgets/context_menu/m3e_menu_anchor.dart';
import '../../widgets/empty_state/empty_state.dart';
import '../../widgets/log_view/anchored_log_list.dart';
import '../../widgets/search/app_bar_search_field.dart';
import '../../widgets/snackbar/app_snackbar.dart';
import 'widgets/runtime_log_row.dart';
import 'widgets/runtime_log_settings_sheet.dart';
import 'widgets/runtime_logs_header.dart';

/// Full-screen viewer for live EasyTier runtime logs with search, per-level
/// filters, in-place tuning, copy, and `.log` file export.
class RuntimeLogsPage extends StatefulWidget {
  const RuntimeLogsPage({super.key, this.controller});

  final RuntimeLogsController? controller;

  @override
  State<RuntimeLogsPage> createState() => _RuntimeLogsPageState();
}

class _RuntimeLogsPageState extends State<RuntimeLogsPage> {
  late final RuntimeLogsController _controller =
      widget.controller ?? RuntimeLogsController(showMessage: showSnackBar);

  @override
  void initState() {
    super.initState();
    _controller.start();
  }

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.runtimeLogsTitle),
        scrolledUnderElevation: 0,
        actions: [
          SignalBuilder(
            builder: (context) {
              final isPaused = _controller.paused.value;
              return IconButton(
                tooltip: isPaused
                    ? l10n.runtimeLogsResume
                    : l10n.runtimeLogsPause,
                icon: Icon(
                  isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                ),
                onPressed: _controller.togglePaused,
              );
            },
          ),
          SignalBuilder(
            builder: (context) => IconButton(
              tooltip: l10n.runtimeLogsExport,
              icon: const Icon(Icons.download_rounded),
              onPressed:
                  _controller.hasVisibleEntries.value &&
                      !_controller.exporting.value
                  ? _controller.exportLogs
                  : null,
            ),
          ),
          IconButton(
            tooltip: l10n.runtimeLogsSettingsTitle,
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => showRuntimeLogSettingsSheet(context, _controller),
          ),
          SignalBuilder(
            builder: (context) {
              final hasVisible = _controller.hasVisibleEntries.value;
              final hasAny = _controller.hasEntries.value;
              return M3EMenuAnchor(
                actions: [
                  M3EMenuAction(
                    label: l10n.runtimeLogsCopy,
                    icon: Icons.copy_rounded,
                    onPressed: hasVisible ? _controller.copyLogs : null,
                  ),
                  M3EMenuAction(
                    label: l10n.runtimeLogsClear,
                    icon: Icons.delete_outline_rounded,
                    onPressed: hasAny ? _controller.clear : null,
                  ),
                ],
                childBuilder: (context, menu) => IconButton(
                  tooltip: l10n.runtimeLogsMoreActions,
                  icon: const Icon(Icons.more_vert_rounded),
                  onPressed: menu.toggleFromAnchor,
                ),
              );
            },
          ),
        ],
        bottom: AppBarSearchField(
          controller: _controller.searchController,
          hintText: l10n.runtimeLogsSearchHint,
          clearTooltip: l10n.runtimeLogsSearchClear,
          hasQuery: _controller.hasQuery,
          onChanged: _controller.setQuery,
          onClear: _controller.clearQuery,
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            RuntimeLogsStatusBanners(controller: _controller),
            RuntimeLogsFilterChips(controller: _controller),
            Expanded(child: _logList()),
          ],
        ),
      ),
    );
  }

  Widget _logList() => SignalBuilder(
    builder: (context) {
      final list = _controller.visibleEntries.value;
      return AnchoredLogList<RuntimeLogEntry, int>(
        items: list,
        keyOf: (entry) => entry.seq,
        topPadding: 4,
        bottomPadding: 88,
        empty: list.isEmpty
            ? EmptyState(
                icon: _controller.hasEntries.value
                    ? Icons.search_off_rounded
                    : Icons.article_outlined,
                title: _controller.hasEntries.value
                    ? context.l10n.runtimeLogsNoMatches
                    : context.l10n.runtimeLogsEmptyTitle,
                message: _controller.hasEntries.value
                    ? context.l10n.runtimeLogsNoMatchesMessage
                    : context.l10n.runtimeLogsEmptyMessage,
              )
            : null,
        itemBuilder: (context, entry, index, totalCount, key) => SignalBuilder(
          key: key,
          builder: (context) => RuntimeLogRow(
            entry: entry,
            index: index,
            totalCount: totalCount,
            expanded: _controller.entryExpanded(entry.seq).value,
            onToggle: () => _controller.toggleExpanded(entry.seq),
            onCopy: () => _controller.copyEntry(entry),
          ),
        ),
      );
    },
  );
}
