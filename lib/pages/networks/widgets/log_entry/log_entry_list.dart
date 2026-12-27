import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/log_entry.dart';

import '../../../../l10n/l10n.dart';
import '../../../../utils/design_tokens.dart';
import '../../../../widgets/log_view/log_view_parts.dart';
import 'log_entry_tile.dart';

/// Log entries, newest first, that keep the entries in view still while
/// newer ones arrive, unless the newest entry is the one being viewed.
class LogEntryList extends StatefulWidget {
  const LogEntryList({
    super.key,
    required this.entries,
    required this.isExpanded,
    required this.onToggle,
  });

  final List<LogEntry> entries;
  final ReadonlySignal<bool> Function(LogEntry entry) isExpanded;
  final ValueChanged<LogEntry> onToggle;

  @override
  State<LogEntryList> createState() => _LogEntryListState();
}

class _LogEntryListState extends State<LogEntryList> {
  final _scroll = ScrollController();
  final _center = UniqueKey();
  final _showBackToTop = ValueNotifier(false);

  /// The entry at scroll offset zero. Newer entries are laid out above it,
  /// in the negative scroll extent, so they never push the viewed ones away.
  LogEntry? _anchor;

  bool get _atTop =>
      !_scroll.hasClients ||
      _scroll.position.pixels <= _scroll.position.minScrollExtent + 1;

  /// Whether the user took over the scroll since [_backToTop] started.
  bool _userScrolled = false;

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
    // Entries above the anchor are only estimated until laid out, so the
    // animation may stop short. Anchor on the newest entry to land exactly.
    setState(() => _anchor = widget.entries.firstOrNull);
    _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _showBackToTop.dispose();
    super.dispose();
  }

  Widget _tile(int index) {
    final entry = widget.entries[index];
    return SignalBuilder(
      key: ObjectKey(entry),
      builder: (context) => LogEntryTile(
        entry: entry,
        index: index,
        totalCount: widget.entries.length,
        expanded: widget.isExpanded(entry).value,
        onToggle: () => widget.onToggle(entry),
      ),
    );
  }

  int _indexOf(Key key) =>
      widget.entries.indexOf((key as ObjectKey).value as LogEntry);

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    var anchor = _anchor == null ? -1 : entries.indexOf(_anchor!);
    // Follow the newest entry while it is in view, or when the anchor is gone.
    if (anchor == -1 || (anchor > 0 && _atTop)) {
      _anchor = entries.firstOrNull;
      anchor = 0;
      if (_scroll.hasClients) _scroll.position.correctPixels(0);
    }

    return Stack(
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (notification) => _onMetrics(notification.metrics),
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification is UserScrollNotification &&
                  notification.direction != ScrollDirection.idle) {
                _userScrolled = true;
              }
              return _onMetrics(notification.metrics);
            },
            child: CustomScrollView(
              controller: _scroll,
              center: _center,
              slivers: [
                // Grows upwards from the anchor, so it lists newest last.
                SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final inset = math.max(
                      0.0,
                      (constraints.crossAxisExtent -
                              AppLayout.readableMaxWidth) /
                          2,
                    );
                    return SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: 16 + inset),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) => _tile(anchor - 1 - index),
                          childCount: anchor,
                          findChildIndexCallback: (key) {
                            final index = _indexOf(key);
                            return index < 0 || index >= anchor
                                ? null
                                : anchor - 1 - index;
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
                      (constraints.crossAxisExtent -
                              AppLayout.readableMaxWidth) /
                          2,
                    );
                    return SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        16 + inset,
                        0,
                        16 + inset,
                        96,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) => _tile(anchor + index),
                          childCount: entries.length - anchor,
                          findChildIndexCallback: (key) {
                            final index = _indexOf(key);
                            return index < anchor ? null : index - anchor;
                          },
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: BackToTopFab(
            visible: _showBackToTop,
            tooltip: context.l10n.logBackToTop,
            onPressed: _backToTop,
          ),
        ),
      ],
    );
  }
}
