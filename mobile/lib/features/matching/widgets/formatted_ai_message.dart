import 'package:flutter/material.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';

/// Renders AI replies cleanly like a modern assistant:
/// parses **bold**, *italic*, numbered lists, and bullet points with zero raw
/// markdown symbols left on screen.
class FormattedAiMessage extends StatelessWidget {
  final String text;
  final Color? textColor;

  const FormattedAiMessage({
    super.key,
    required this.text,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final resolvedTextColor = textColor ?? p.textPrimary;
    final blocks = text
        .replaceAll('\r\n', '\n')
        .split('\n')
        .map((line) => line.trimRight())
        .toList();

    final widgets = <Widget>[];
    for (int i = 0; i < blocks.length; i++) {
      final line = blocks[i].trim();
      if (line.isEmpty) {
        if (widgets.isNotEmpty) {
          widgets.add(const SizedBox(height: 8));
        }
        continue;
      }

      // Bullet point: "- ", "* ", "• "
      final bulletMatch = RegExp(r'^[-*•]\s+(.+)$').firstMatch(line);
      if (bulletMatch != null) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 5.5,
                  height: 5.5,
                  margin: const EdgeInsets.only(top: 7, right: 9),
                  decoration: BoxDecoration(
                    color: p.accent,
                    shape: BoxShape.circle,
                  ),
                ),
                Expanded(
                  child: _buildRichLine(
                    context,
                    bulletMatch.group(1)!,
                    resolvedTextColor,
                    p.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      // Numbered list item: "1. ", "2. "
      final numMatch = RegExp(r'^(\d+)\.\s+(.+)$').firstMatch(line);
      if (numMatch != null) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 20,
                  height: 20,
                  margin: const EdgeInsets.only(top: 1, right: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    numMatch.group(1)!,
                    style: AppTextStyles.bodySmall.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: p.accent,
                    ),
                  ),
                ),
                Expanded(
                  child: _buildRichLine(
                    context,
                    numMatch.group(2)!,
                    resolvedTextColor,
                    p.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      // Regular paragraph line
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: _buildRichLine(context, line, resolvedTextColor, p.textPrimary),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  Widget _buildRichLine(
    BuildContext context,
    String raw,
    Color baseColor,
    Color boldColor,
  ) {
    final baseStyle = AppTextStyles.body.copyWith(
      fontSize: 13.8,
      height: 1.48,
      color: baseColor,
    );

    final spans = <InlineSpan>[];
    final tokenPattern = RegExp(r'(\*\*[^*]+\*\*|\*[^*]+\*)');
    int lastEnd = 0;

    for (final match in tokenPattern.allMatches(raw)) {
      if (match.start > lastEnd) {
        spans.add(TextSpan(text: raw.substring(lastEnd, match.start)));
      }
      final token = match.group(0)!;
      if (token.startsWith('**') && token.endsWith('**')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: baseStyle.copyWith(
              fontWeight: FontWeight.w800,
              color: boldColor,
            ),
          ),
        );
      } else if (token.startsWith('*') && token.endsWith('*')) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: baseStyle.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      }
      lastEnd = match.end;
    }

    if (lastEnd < raw.length) {
      spans.add(TextSpan(text: raw.substring(lastEnd)));
    }

    return RichText(
      textScaler: MediaQuery.textScalerOf(context),
      text: TextSpan(style: baseStyle, children: spans),
    );
  }
}
