import 'package:material_ui/material_ui.dart';

import '../../../../models/network_card_data.dart';

/// The origin available to the route while a card opens it.
Rect? _networkCardOrigin;

Rect? takeNetworkCardOrigin() {
  final origin = _networkCardOrigin;
  _networkCardOrigin = null;
  return origin;
}

/// Keeps card keys distinct from other GlobalObjectKeys for the same data.
class NetworkCardKey extends GlobalObjectKey<State<StatefulWidget>> {
  const NetworkCardKey(NetworkCardData super.value);
}

/// Measures the card when navigation begins, after any scroll or layout change.
void withNetworkCardOrigin(NetworkCardData card, VoidCallback open) {
  final context = NetworkCardKey(card).currentContext;
  final box = context?.findRenderObject();
  if (context != null && box is RenderBox && box.hasSize) {
    final navigator = Navigator.of(context);
    final origin = box.localToGlobal(
      Offset.zero,
      ancestor: navigator.context.findRenderObject(),
    );
    _networkCardOrigin = origin & box.size;
  }
  try {
    open();
  } finally {
    _networkCardOrigin = null;
  }
}
