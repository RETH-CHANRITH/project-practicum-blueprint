import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';

/// Clean, solid-surface Job Description card displaying emoji-free paragraphs
/// and bullet points separated from location/contact metadata.
class JobDescriptionCard extends StatelessWidget {
  final List<String> paragraphs;
  final bool isLoading;

  const JobDescriptionCard({
    super.key,
    required this.paragraphs,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasContent = paragraphs.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.border),
        boxShadow: [
          BoxShadow(
            color: p.shadowColor,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: p.isDark ? 0.18 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.description_outlined,
                  size: 18,
                  color: p.accent,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                context.l10n.jobDescription,
                style: AppTextStyles.h3.copyWith(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: p.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOutCubic,
            child: (isLoading && !hasContent)
                ? const _LoadingLines(key: ValueKey('loading'))
                : hasContent
                    ? Column(
                        key: const ValueKey('content'),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (int i = 0; i < paragraphs.length; i++) ...[
                            if (i > 0) const SizedBox(height: 10),
                            _buildParagraph(p, paragraphs[i]),
                          ],
                        ],
                      )
                    : Text(
                        'No detailed description provided by the source listing.',
                        key: const ValueKey('empty'),
                        style: AppTextStyles.body.copyWith(
                          fontSize: 14,
                          height: 1.55,
                          color: p.textSecondary,
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildParagraph(AppThemePalette p, String text) {
    if (text.startsWith('• ')) {
      final item = text.substring(2).trim();
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(top: 8, right: 10),
            decoration: BoxDecoration(
              color: p.accent,
              shape: BoxShape.circle,
            ),
          ),
          Expanded(
            child: Text(
              item,
              style: AppTextStyles.body.copyWith(
                fontSize: 14,
                height: 1.55,
                color: p.textSecondary,
              ),
            ),
          ),
        ],
      );
    }

    return Text(
      text,
      style: AppTextStyles.body.copyWith(
        fontSize: 14.2,
        height: 1.6,
        color: p.textSecondary,
      ),
    );
  }
}

class _LoadingLines extends StatelessWidget {
  const _LoadingLines({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _bar(p, double.infinity),
        const SizedBox(height: 10),
        _bar(p, double.infinity),
        const SizedBox(height: 10),
        _bar(p, 220),
      ],
    );
  }

  Widget _bar(AppThemePalette p, double width) {
    return Container(
      width: width,
      height: 12,
      decoration: BoxDecoration(
        color: p.surfaceSubtle,
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}
