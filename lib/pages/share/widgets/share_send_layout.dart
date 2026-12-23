import 'package:material_ui/material_ui.dart';

import 'share_page_body.dart';

/// Responsive frame for the QR share sender:
/// - Below [wideBreakpoint]: single scrollable column via [SharePageBody].
/// - At or above [wideBreakpoint]: scrollable configuration pane on the left
///   and a pinned QR stream card on the right.
class ShareSendLayout extends StatelessWidget {
  const ShareSendLayout({
    super.key,
    required this.summary,
    required this.options,
    required this.streamCard,
    required this.streamSettings,
  });

  static const double wideBreakpoint = 840.0;
  static const double maxWidth = 1120.0;

  final Widget summary;
  final Widget options;
  final Widget streamCard;
  final Widget streamSettings;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < wideBreakpoint) {
        return SharePageBody(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [summary, options, streamCard, streamSettings],
          ),
        );
      }
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 6,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 16, 12, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [summary, options, streamSettings],
                  ),
                ),
              ),
              Expanded(
                flex: 5,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(12, 16, 24, 24),
                    child: streamCard,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
