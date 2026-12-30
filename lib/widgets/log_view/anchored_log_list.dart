import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../sliver_readable_padding.dart';
import 'log_view_parts.dart';

/// Reverse-growing anchored list for newest-first logs.
///
/// Entries newer than the anchored item are laid out above it in the negative
/// scroll extent so they never push the viewed viewport downward. When the user
/// is already at the top or the anchor is evicted, the list re-anchors on the
/// newest item.
class AnchoredLogList<T, K> extends StatefulWidget {
  const AnchoredLogList({
    super.key,
    required this.items,
    required this.keyOf,
    required this.itemBuilder,
    this.empty,
    this.topPadding = 0,
    this.bottomPadding = 96,
  });

  final List<T> items;
  final K Function(T item) keyOf;
  final Widget Function(
    BuildContext context,
    T item,
    int index,
    int totalCount,
    Key key,
  )
  itemBuilder;
  final Widget? empty;
  final double topPadding;
  final double bottomPadding;

  @override
  State<AnchoredLogList<T, K>> createState() => _AnchoredLogListState<T, K>();
}

class _AnchoredLogListState<T, K> extends State<AnchoredLogList<T, K>> {
  late final ScrollController _scroll;
  final _center = UniqueKey();
  final _showBackToTop = ValueNotifier(false);
  K? _anchorKey;
  bool _userScrolled = false;

  double get _topOffset => 0 - widget.topPadding;

  bool get _atTop =>
      !_scroll.hasClients ||
      _scroll.position.pixels <= _scroll.position.minScrollExtent + 1;

  @override
  void initState() {
    super.initState();
    _scroll = ScrollController(initialScrollOffset: _topOffset);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _showBackToTop.dispose();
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
    if (!mounted || _userScrolled || widget.items.isEmpty) return;
    // Entries above the anchor are only estimated until laid out, so the
    // animation may stop short. Anchor on the newest entry to land exactly.
    setState(() => _anchorKey = widget.keyOf(widget.items.first));
    _scroll.jumpTo(_topOffset);
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) {
      _anchorKey = null;
      _showBackToTop.value = false;
      return widget.empty ?? const SizedBox.shrink();
    }

    final indexByKey = <K, int>{
      for (var i = 0; i < items.length; i++) widget.keyOf(items[i]): i,
    };
    var anchor = _anchorKey == null ? -1 : (indexByKey[_anchorKey] ?? -1);
    // Follow the newest entry while it is in view or when the anchor is gone.
    if (anchor == -1 || (anchor > 0 && _atTop)) {
      _anchorKey = widget.keyOf(items.first);
      anchor = 0;
      if (_scroll.hasClients) _scroll.position.correctPixels(_topOffset);
    }

    Widget buildItem(int realIndex) {
      final item = items[realIndex];
      return widget.itemBuilder(
        context,
        item,
        realIndex,
        items.length,
        ValueKey<K>(widget.keyOf(item)),
      );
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
              } else if (notification is ScrollEndNotification &&
                  _atTop &&
                  widget.items.isNotEmpty &&
                  _anchorKey != widget.keyOf(widget.items.first)) {
                setState(() {});
              }
              return _onMetrics(notification.metrics);
            },
            child: CustomScrollView(
              controller: _scroll,
              center: _center,
              slivers: [
                // Grows upwards from the anchor, so it lists newest last.
                SliverReadablePadding(
                  top: widget.topPadding,
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => buildItem(anchor - 1 - index),
                      childCount: anchor,
                      findChildIndexCallback: (key) {
                        final i = indexByKey[(key as ValueKey<K>).value];
                        return i == null || i >= anchor ? null : anchor - 1 - i;
                      },
                    ),
                  ),
                ),
                SliverReadablePadding(
                  key: _center,
                  bottom: widget.bottomPadding,
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => buildItem(anchor + index),
                      childCount: items.length - anchor,
                      findChildIndexCallback: (key) {
                        final i = indexByKey[(key as ValueKey<K>).value];
                        return i == null || i < anchor ? null : i - anchor;
                      },
                    ),
                  ),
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
