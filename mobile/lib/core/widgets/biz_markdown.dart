import 'package:flutter/material.dart';

/// Clean, zero-dependency Markdown renderer supporting headings, bold spans, inline code, and bullets.
class BizMarkdownText extends StatelessWidget {
  const BizMarkdownText({
    super.key,
    required this.data,
    this.textColor,
  });

  final String data;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseStyle = (theme.textTheme.bodyMedium ?? const TextStyle())
        .copyWith(color: textColor, height: 1.42);
    final lines = data.split('\n');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final raw in lines)
          if (raw.trim().isEmpty)
            const SizedBox(height: 6)
          else if (raw.startsWith('### '))
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Text(
                raw.substring(4),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
            )
          else if (raw.startsWith('## '))
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Text(
                raw.substring(3),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
            )
          else if (raw.trimLeft().startsWith('- ') ||
              raw.trimLeft().startsWith('* '))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• ', style: baseStyle.copyWith(fontWeight: FontWeight.w700)),
                  Expanded(
                    child: _RichInlineText(
                      text: raw.trimLeft().substring(2),
                      baseStyle: baseStyle,
                    ),
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _RichInlineText(text: raw, baseStyle: baseStyle),
            ),
      ],
    );
  }
}

class _RichInlineText extends StatelessWidget {
  const _RichInlineText({required this.text, required this.baseStyle});

  final String text;
  final TextStyle baseStyle;

  @override
  Widget build(BuildContext context) {
    final codeBg = Theme.of(context).colorScheme.surfaceContainerHighest;
    final spans = <InlineSpan>[];
    final pattern = RegExp(r'(\*\*.*?\*\*|`[^`]+`)');
    var cursor = 0;

    for (final match in pattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      final token = match.group(0)!;
      if (token.startsWith('**') && token.endsWith('**') && token.length > 4) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      } else if (token.startsWith('`') &&
          token.endsWith('`') &&
          token.length > 2) {
        spans.add(
          TextSpan(
            text: ' ${token.substring(1, token.length - 1)} ',
            style: TextStyle(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
              backgroundColor: codeBg,
            ),
          ),
        );
      } else {
        spans.add(TextSpan(text: token));
      }
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return Text.rich(TextSpan(style: baseStyle, children: spans));
  }
}
