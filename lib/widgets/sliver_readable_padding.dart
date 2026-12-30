import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../utils/design_tokens.dart';

/// Centers [sliver] within [AppLayout.readableMaxWidth] while keeping sliver
/// laziness intact.
class SliverReadablePadding extends StatelessWidget {
  const SliverReadablePadding({
    super.key,
    this.horizontal = 16,
    this.top = 0,
    this.bottom = 0,
    required this.sliver,
  });

  final double horizontal;
  final double top;
  final double bottom;
  final Widget sliver;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final inset = math.max(
        0.0,
        (constraints.crossAxisExtent - AppLayout.readableMaxWidth) / 2,
      );
      return SliverPadding(
        padding: EdgeInsets.fromLTRB(
          horizontal + inset,
          top,
          horizontal + inset,
          bottom,
        ),
        sliver: sliver,
      );
    },
  );
}
