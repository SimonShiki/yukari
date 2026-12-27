import 'package:material_ui/material_ui.dart';

import '../../utils/design_tokens.dart';
import 'form_section.dart';

/// Scrollable page of [FormSection]s: adaptive window margins, a readable
/// maximum width, bottom safe-area inset, and even gaps between sections.
class SectionList extends StatelessWidget {
  const SectionList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return LayoutBuilder(
      builder: (context, constraints) {
        final margin = pageMarginFor(constraints.maxWidth);
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(margin, 24, margin, 32 + bottomInset),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppLayout.readableMaxWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 32,
                children: children,
              ),
            ),
          ),
        );
      },
    );
  }
}
