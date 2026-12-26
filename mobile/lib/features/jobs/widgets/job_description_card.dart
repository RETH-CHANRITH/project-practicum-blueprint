import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';

/// Clean, structured Job Description card displaying section headings (`## `),
/// crisp bullet points (`• `), and readable paragraphs with smooth expand/collapse
/// when descriptions are long.
class JobDescriptionCard extends StatefulWidget {
  final List<String> paragraphs;
  final bool isLoading;

  const JobDescriptionCard({
    super.key,
    required this.paragraphs,
    this.isLoading = false,
  });

  @override
  State<JobDescriptionCard> createState() => _JobDescriptionCardState();
}

class _JobDescriptionCardState extends State<JobDescriptionCard> {
  static const int _collapsedBlockLimit = 7;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final hasContent = widget.paragraphs.isNotEmpty;
    final isCollapsible = widget.paragraphs.length > _collapsedBlockLimit;
    final visibleBlocks = (isCollapsible && !_expanded)
        ? widget.paragraphs.take(_collapsedBlockLimit).toList()
        : widget.paragraphs;

    return SnowCapOverlay(
      borderRadius: 20,
      thickness: 4.4,
      horizontalInset: 14,
      seed: 163,
      child: Container(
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
              Expanded(
                child: Text(
                  l10n.jobDescription,
                  style: AppTextStyles.h3.copyWith(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: p.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AnimatedSize(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              switchInCurve: Curves.easeOutCubic,
              child: (widget.isLoading && !hasContent)
                  ? const _LoadingLines(key: ValueKey('loading'))
                  : hasContent
                      ? Column(
                          key: ValueKey('content_${visibleBlocks.length}'),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (int i = 0; i < visibleBlocks.length; i++) ...[
                              if (i > 0)
                                SizedBox(
                                  height: visibleBlocks[i].startsWith('## ')
                                      ? 16
                                      : (visibleBlocks[i].startsWith('• ')
                                          ? 8
                                          : 11),
                                ),
                              _buildBlock(p, visibleBlocks[i]),
                            ],
                          ],
                        )
                      : Text(
                          l10n.t(
                            'Full details are available on the original job posting — tap Apply Now below to view.',
                            'ព័ត៌មានលម្អិតពេញលេញមាននៅលើគេហទំព័រដើម — ចុច Apply Now ខាងក្រោមដើម្បីមើល។',
                          ),
                          key: const ValueKey('empty'),
                          style: AppTextStyles.body.copyWith(
                            fontSize: 14,
                            height: 1.55,
                            color: p.textSecondary,
                          ),
                        ),
            ),
          ),
          if (hasContent && isCollapsible) ...[
            const SizedBox(height: 14),
            PressScale(
              onTap: () => setState(() => _expanded = !_expanded),
              pressedScale: 0.97,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: p.isDark ? 0.14 : 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _expanded
                          ? l10n.t('Show Less', 'បង្ហាញតិច')
                          : l10n.t(
                              'Read Full Description (+${widget.paragraphs.length - _collapsedBlockLimit})',
                              'អានលម្អិតទាំងអស់ (+${widget.paragraphs.length - _collapsedBlockLimit})',
                            ),
                      style: AppTextStyles.bodySmall.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: p.accent,
                      ),
                    ),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _expanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: p.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    ),
    );
  }

  Widget _buildBlock(AppThemePalette p, String text) {
    if (text.startsWith('## ')) {
      final heading = text.substring(3).trim();
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 3.5,
            height: 16,
            margin: const EdgeInsets.only(right: 9),
            decoration: BoxDecoration(
              color: p.accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Expanded(
            child: Text(
              heading,
              style: AppTextStyles.h3.copyWith(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: p.textPrimary,
                letterSpacing: -0.1,
              ),
            ),
          ),
        ],
      );
    }

    if (text.startsWith('• ')) {
      final item = text.substring(2).trim();
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(top: 8.5, right: 10),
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
                height: 1.58,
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
        height: 1.62,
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
