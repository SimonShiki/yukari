import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:m3e_core/m3e_core.dart' show M3EButton, M3EButtonStyle;
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/models.dart';

import '../../controllers/settings/runtime_logs_controller.dart';
import '../../l10n/l10n.dart';
import '../../utils/design_tokens.dart';
import '../../widgets/context_menu/m3e_menu_anchor.dart';
import '../../widgets/empty_state/empty_state.dart';
import '../../widgets/inline_banner/inline_banner.dart';
import '../../widgets/log_view/log_view_parts.dart';
import '../../widgets/snackbar/app_snackbar.dart';
import 'widgets/runtime_log_row.dart';
import 'widgets/runtime_log_settings_sheet.dart';

/// Full-screen viewer for live EasyTier runtime logs with search, per-level
/// filters, in-place tuning, copy, and `.log` file export.
class RuntimeLogsPage extends StatefulWidget {
  const RuntimeLogsPage({super.key, this.controller});

  final RuntimeLogsController? controller;

  @override
  State<RuntimeLogsPage> createState() => _RuntimeLogsPageState();
}

class _RuntimeLogsPageState extends State<RuntimeLogsPage> {
  static const double _searchBarHeight = 72;
  static const _filterLevels = [
    RuntimeLogLevel.error,
    RuntimeLogLevel.warn,
    RuntimeLogLevel.info,
    RuntimeLogLevel.debug,
    RuntimeLogLevel.trace,
  ];

  late final RuntimeLogsController _controller =
      widget.controller ?? RuntimeLogsController(showMessage: showSnackBar);
  final _scroll = ScrollController();
  final _center = UniqueKey();
  final _showBackToTop = ValueNotifier(false);
  final _menuKey = GlobalKey();
  RuntimeLogEntry? _anchor;
  bool _userScrolled = false;

  bool get _atTop =>
      !_scroll.hasClients ||
      _scroll.position.pixels <= _scroll.position.minScrollExtent + 1;

  @override
  void initState() {
    super.initState();
    _controller.start();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _showBackToTop.dispose();
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  bool _onMetrics(ScrollMetrics metrics) {
    _showBackToTop.value =
        metrics.pixels - metrics.minScrollExtent > metrics.viewportDimension;
    return false;
  }

  Future<void> _backToTop() async {
    _userScrolled = false;
    await _scroll.animateTo(
      _scroll.position.minScrollExtent,
      duration: Durations.long2,
      curve: Easing.emphasizedDecelerate,
    );
    if (!mounted || _userScrolled) return;
    setState(() => _anchor = _controller.visibleEntries.peek().firstOrNull);
    _scroll.jumpTo(0);
  }

  void _openMenu(M3EMenuAnchorController menu) {
    if (menu.isOpen) return menu.close();
    final box = _menuKey.currentContext!.findRenderObject()! as RenderBox;
    menu.openAt(box.localToGlobal(Offset.zero) & box.size);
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
                  key: _menuKey,
                  tooltip: l10n.runtimeLogsMoreActions,
                  icon: const Icon(Icons.more_vert_rounded),
                  onPressed: () => _openMenu(menu),
                ),
              );
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(_searchBarHeight),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppLayout.readableMaxWidth,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: SearchBar(
                  controller: _controller.searchController,
                  hintText: l10n.runtimeLogsSearchHint,
                  leading: const Icon(Icons.search_rounded),
                  elevation: const WidgetStatePropertyAll<double>(0),
                  onChanged: _controller.setQuery,
                  trailing: [
                    SignalBuilder(
                      builder: (context) => _controller.hasQuery.value
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded),
                              tooltip: l10n.runtimeLogsSearchClear,
                              onPressed: _controller.clearQuery,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                _statusBanners(context),
                _filterChips(),
                Expanded(child: _logList()),
              ],
            ),
            Positioned(
              right: 16,
              bottom: 16,
              child: BackToTopFab(
                visible: _showBackToTop,
                tooltip: l10n.logBackToTop,
                onPressed: _backToTop,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusBanners(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppLayout.readableMaxWidth),
        child: Column(
          children: [
            SignalBuilder(
              builder: (context) {
                if (_controller.logLevel.value != RuntimeLogLevel.off) {
                  return const SizedBox.shrink();
                }
                return InlineBanner(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  message: l10n.runtimeLogsDisabledHint,
                  action: M3EButton(
                    style: M3EButtonStyle.tonal,
                    onPressed: () =>
                        _controller.setLogLevel(RuntimeLogLevel.info),
                    child: Text(l10n.settingsLogLevelInfo),
                  ),
                );
              },
            ),
            SignalBuilder(
              builder: (context) {
                if (!_controller.dropped.value) return const SizedBox.shrink();
                return InlineBanner(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  tone: InlineBannerTone.warning,
                  icon: Icons.warning_amber_rounded,
                  message: l10n.runtimeLogsDroppedBanner,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChips() => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppLayout.readableMaxWidth),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            spacing: 8,
            children: [
              _chip(null),
              for (final level in _filterLevels) _chip(level),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _chip(RuntimeLogLevel? level) => SignalBuilder(
    builder: (context) {
      final l10n = context.l10n;
      final selected = _controller.chipSelected(level).value;
      final count = _controller.chipCount(level).value;
      final label = level == null
          ? l10n.runtimeLogsFilterAll
          : runtimeLogLevelLabel(l10n, level);
      return FilterChip(
        label: Text('$label $count'),
        selected: selected,
        onSelected: level != null && count == 0 && !selected
            ? null
            : (_) => _controller.setFilterLevel(level),
      );
    },
  );

  Widget _logList() => SignalBuilder(
    builder: (context) {
      final list = _controller.visibleEntries.value;
      if (list.isEmpty) {
        _anchor = null;
        return EmptyState(
          icon: _controller.hasEntries.value
              ? Icons.search_off_rounded
              : Icons.article_outlined,
          title: _controller.hasEntries.value
              ? context.l10n.runtimeLogsNoMatches
              : context.l10n.runtimeLogsEmptyTitle,
          message: _controller.hasEntries.value
              ? context.l10n.runtimeLogsNoMatchesMessage
              : context.l10n.runtimeLogsEmptyMessage,
        );
      }
      var anchor = _anchor == null
          ? -1
          : list.indexWhere((e) => e.seq == _anchor!.seq);
      // Follow the newest entry while it is in view or when the anchor is gone.
      if (anchor == -1 || (anchor > 0 && _atTop)) {
        _anchor = list.first;
        anchor = 0;
        if (_scroll.hasClients) _scroll.position.correctPixels(0);
      }
      final indexBySeq = <int, int>{
        for (var i = 0; i < list.length; i++) list[i].seq: i,
      };
      Widget rowAt(int realIndex) {
        final entry = list[realIndex];
        return SignalBuilder(
          key: ValueKey(entry.seq),
          builder: (context) => RuntimeLogRow(
            entry: entry,
            index: realIndex,
            totalCount: list.length,
            expanded: _controller.entryExpanded(entry.seq).value,
            onToggle: () => _controller.toggleExpanded(entry.seq),
            onCopy: () => _controller.copyEntry(entry),
          ),
        );
      }

      return NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) => _onMetrics(n.metrics),
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n is UserScrollNotification &&
                n.direction != ScrollDirection.idle) {
              _userScrolled = true;
            }
            return _onMetrics(n.metrics);
          },
          child: CustomScrollView(
            controller: _scroll,
            center: _center,
            slivers: [
              SliverLayoutBuilder(
                builder: (context, constraints) {
                  final inset = math.max(
                    0.0,
                    (constraints.crossAxisExtent - 840) / 2,
                  );
                  return SliverPadding(
                    padding: EdgeInsets.fromLTRB(16 + inset, 4, 16 + inset, 0),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => rowAt(anchor - 1 - index),
                        childCount: anchor,
                        findChildIndexCallback: (key) {
                          final i = indexBySeq[(key as ValueKey<int>).value];
                          return i == null || i >= anchor
                              ? null
                              : anchor - 1 - i;
                        },
                      ),
                    ),
                  );
                },
              ),
              SliverLayoutBuilder(
                key: _center,
                builder: (context, constraints) {
                  final inset = math.max(
                    0.0,
                    (constraints.crossAxisExtent - 840) / 2,
                  );
                  return SliverPadding(
                    padding: EdgeInsets.fromLTRB(16 + inset, 0, 16 + inset, 88),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => rowAt(anchor + index),
                        childCount: list.length - anchor,
                        findChildIndexCallback: (key) {
                          final i = indexBySeq[(key as ValueKey<int>).value];
                          return i == null || i < anchor ? null : i - anchor;
                        },
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}
