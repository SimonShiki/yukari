import 'package:flutter/gestures.dart';
import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';

const _emojiShortcodes = <String, String>{
  'rotating_light': '🚨',
  'sparkles': '✨',
  'hammer_and_wrench': '🛠️',
  'wrench': '🔧',
  'bug': '🐛',
  'rocket': '🚀',
  'lock': '🔒',
  'memo': '📝',
  'zap': '⚡',
  'fire': '🔥',
  'package': '📦',
  'warning': '⚠️',
  'boom': '💥',
};

final _headingRe = RegExp(r'^(#{1,4})\s+(.*)$');
final _listItemRe = RegExp(r'^\s*[-*]\s+(.*)$');
final _quoteRe = RegExp(r'^>\s?(.*)$');
final _inlineRe = RegExp(
  r'`([^`]+)`|\[([^\]]+)\]\(((?:[^()\s]+|\([^()\s]*\))+)\)|\*\*([^*]+)\*\*|\*([^*\n]+)\*|:([a-z0-9_+-]+):',
  caseSensitive: false,
);

/// Minimal renderer for safe release-note Markdown inside the update dialog.
class UpdateMarkdown extends StatelessWidget {
  const UpdateMarkdown({
    super.key,
    required this.markdown,
    required this.onOpenLink,
  });

  final String markdown;
  final void Function(Uri url) onOpenLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lines = markdown
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    final children = <Widget>[];
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        children.add(const SizedBox(height: 6));
        continue;
      }
      final heading = _headingRe.firstMatch(line);
      if (heading != null) {
        final level = heading.group(1)!.length;
        final style = level == 1
            ? theme.emphasizedTextTheme.titleMedium
            : theme.emphasizedTextTheme.titleSmall;
        children.add(
          Padding(
            padding: EdgeInsets.only(top: children.isEmpty ? 0 : 8, bottom: 2),
            child: _InlineMarkdownText(
              text: heading.group(2)!.trim(),
              style: style,
              onOpenLink: onOpenLink,
            ),
          ),
        );
        continue;
      }
      final item = _listItemRe.firstMatch(line);
      if (item != null) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 2, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('• ', style: theme.textTheme.bodyMedium),
                Expanded(
                  child: _InlineMarkdownText(
                    text: item.group(1)!.trim(),
                    style: theme.textTheme.bodyMedium,
                    onOpenLink: onOpenLink,
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }
      final quote = _quoteRe.firstMatch(line);
      if (quote != null) {
        children.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              border: Border(
                left: BorderSide(color: theme.colorScheme.primary, width: 3),
              ),
              borderRadius: BorderRadius.circular(6),
            ),
            child: _InlineMarkdownText(
              text: quote.group(1)!.trim(),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              onOpenLink: onOpenLink,
            ),
          ),
        );
        continue;
      }
      children.add(
        _InlineMarkdownText(
          text: trimmed,
          style: theme.textTheme.bodyMedium,
          onOpenLink: onOpenLink,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}

class _InlineMarkdownText extends StatefulWidget {
  const _InlineMarkdownText({
    required this.text,
    required this.style,
    required this.onOpenLink,
  });

  final String text;
  final TextStyle? style;
  final void Function(Uri url) onOpenLink;

  @override
  State<_InlineMarkdownText> createState() => _InlineMarkdownTextState();
}

class _InlineMarkdownTextState extends State<_InlineMarkdownText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  List<InlineSpan> _buildSpans(String input, TextStyle base, ColorScheme cs) {
    final spans = <InlineSpan>[];
    var last = 0;
    for (final match in _inlineRe.allMatches(input)) {
      if (match.start > last) {
        spans.add(TextSpan(text: input.substring(last, match.start)));
      }
      final code = match.group(1);
      final label = match.group(2);
      final href = match.group(3);
      final bold = match.group(4);
      final italic = match.group(5);
      final shortcode = match.group(6);
      if (code != null) {
        spans.add(
          TextSpan(
            text: code,
            style: base.copyWith(
              fontFamily: 'monospace',
              color: cs.primary,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
        );
      } else if (label != null && href != null) {
        final uri = Uri.tryParse(href);
        if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
          final recognizer = TapGestureRecognizer()
            ..onTap = () => widget.onOpenLink(uri);
          _recognizers.add(recognizer);
          spans.add(
            TextSpan(
              text: label,
              style: base.copyWith(
                color: cs.primary,
                decoration: TextDecoration.underline,
              ),
              recognizer: recognizer,
            ),
          );
        } else {
          spans.add(TextSpan(text: label));
        }
      } else if (bold != null) {
        spans.add(
          TextSpan(
            style: base.copyWith(fontWeight: FontWeight.w700),
            children: _buildSpans(
              bold,
              base.copyWith(fontWeight: FontWeight.w700),
              cs,
            ),
          ),
        );
      } else if (italic != null) {
        spans.add(
          TextSpan(
            style: base.copyWith(fontStyle: FontStyle.italic),
            children: _buildSpans(
              italic,
              base.copyWith(fontStyle: FontStyle.italic),
              cs,
            ),
          ),
        );
      } else if (shortcode != null) {
        spans.add(
          TextSpan(
            text: _emojiShortcodes[shortcode.toLowerCase()] ?? match.group(0),
          ),
        );
      }
      last = match.end;
    }
    if (last < input.length) {
      spans.add(TextSpan(text: input.substring(last)));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final theme = Theme.of(context);
    final base =
        widget.style ?? theme.textTheme.bodyMedium ?? const TextStyle();
    return Text.rich(
      TextSpan(
        style: base,
        children: _buildSpans(widget.text, base, theme.colorScheme),
      ),
    );
  }
}
