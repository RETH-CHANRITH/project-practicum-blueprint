import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/match_recommendation.dart';
import '../../../shared/widgets/company_avatar.dart';
import '../../../shared/widgets/match_gauge.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/source_badge_pill.dart';

/// Modern, dynamic AI Match card with real hybrid score gauge, animated
/// breakdown bar(s), match-tier badge, matched/missing skill chips, and Ask AI CTA.
class MatchBreakdownCard extends StatelessWidget {
  final MatchRecommendation recommendation;
  final bool isBookmarked;
  final VoidCallback? onTap;
  final VoidCallback? onBookmarkToggle;
  final VoidCallback? onAskAi;

  const MatchBreakdownCard({
    super.key,
    required this.recommendation,
    this.isBookmarked = false,
    this.onTap,
    this.onBookmarkToggle,
    this.onAskAi,
  });

  double _normalizeRatio(double value) {
    if (value <= 0) return 0.0;
    return (value > 1.0 ? value / 100.0 : value).clamp(0.0, 1.0);
  }

  ({String label, Color bg, Color fg}) _tierBadge(
    int score,
    AppThemePalette p,
    AppStrings l10n,
  ) {
    if (score >= 70) {
      return (
        label: l10n.strongMatch,
        bg: p.isDark ? const Color(0xFF0E2A22) : const Color(0xFFECFDF5),
        fg: p.isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
      );
    }
    if (score >= 55) {
      return (
        label: l10n.goodMatch,
        bg: p.accentSoft,
        fg: p.accent,
      );
    }
    return (
      label: l10n.aiSuggested,
      bg: p.isDark ? const Color(0xFF2B2010) : const Color(0xFFFFF7ED),
      fg: p.isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final job = recommendation.job;
    final score = recommendation.matchScore;
    final skillRatio = _normalizeRatio(recommendation.requiredSkillCoverage);
    final semanticRatio = _normalizeRatio(recommendation.semanticSimilarity);
    final hasExplicitSkills = recommendation.matchedSkills.isNotEmpty ||
        recommendation.missingSkills.isNotEmpty;
    final tier = _tierBadge(score, p, l10n);

    return PressScale(
      onTap: onTap,
      pressedScale: 0.985,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: p.border),
          boxShadow: [
            BoxShadow(
              color: p.shadowColor,
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top badge row: Match tier pill + bookmark heart
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: tier.bg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 12.5,
                        color: tier.fg,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        tier.label,
                        style: AppTextStyles.bodySmall.copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: tier.fg,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: SourceBadgePill(
                    source: job.source,
                    sourceUrl: job.sourceUrl,
                    compact: true,
                  ),
                ),
                const Spacer(),
                if (onBookmarkToggle != null)
                  InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onBookmarkToggle!();
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        transitionBuilder: (child, anim) =>
                            ScaleTransition(scale: anim, child: child),
                        child: Icon(
                          isBookmarked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          key: ValueKey(isBookmarked),
                          size: 21,
                          color: isBookmarked ? p.accent : p.textMuted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 12),

            // Middle: Company avatar + title/location + live animated MatchGauge
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                CompanyAvatar(
                  company: job.company,
                  logoUrl: job.companyLogoUrl,
                  size: 46,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        job.company,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodySmall.copyWith(
                          fontSize: 12.5,
                          color: p.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        job.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.h3.copyWith(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: p.textPrimary,
                          height: 1.24,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 13.5,
                            color: p.accent,
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              job.location,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.bodySmall.copyWith(
                                fontSize: 12,
                                color: p.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                MatchGauge(
                  score: score,
                  size: 52,
                  strokeWidth: 5,
                ),
              ],
            ),

            const SizedBox(height: 14),

            // Animated AI Match Breakdown Bar(s)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: p.surfaceSubtle,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.border),
              ),
              child: hasExplicitSkills
                  ? Row(
                      children: [
                        Expanded(
                          child: _AnimatedScoreBar(
                            label: l10n.aiSemantic,
                            ratio: semanticRatio,
                            color: p.accent,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _AnimatedScoreBar(
                            label: l10n.skillMatch,
                            ratio: skillRatio,
                            color: const Color(0xFF10B981),
                          ),
                        ),
                      ],
                    )
                  : _AnimatedScoreBar(
                      label: 'AI Semantic Profile Fit',
                      ratio: semanticRatio > 0 ? semanticRatio : score / 100.0,
                      color: tier.fg,
                    ),
            ),

            // Matched & Missing Skills (only shown when present)
            if (hasExplicitSkills) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ...recommendation.matchedSkills.take(4).map(
                        (s) => _SkillPill(
                          label: s,
                          icon: Icons.check_circle_rounded,
                          bgColor: p.isDark
                              ? const Color(0xFF0E2A22)
                              : const Color(0xFFECFDF5),
                          fgColor: p.isDark
                              ? const Color(0xFF34D399)
                              : const Color(0xFF059669),
                        ),
                      ),
                  ...recommendation.missingSkills.take(2).map(
                        (s) => _SkillPill(
                          label: s,
                          icon: Icons.add_circle_outline_rounded,
                          bgColor: p.isDark
                              ? const Color(0xFF2B2010)
                              : const Color(0xFFFFF7ED),
                          fgColor: p.isDark
                              ? const Color(0xFFFBBF24)
                              : const Color(0xFFD97706),
                        ),
                      ),
                ],
              ),
            ],

            const SizedBox(height: 14),

            // Footer: Salary + Ask AI + View Job CTA
            Row(
              children: [
                Expanded(
                  child: Text(
                    job.formattedSalary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyMedium.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: p.textPrimary,
                    ),
                  ),
                ),
                if (onAskAi != null) ...[
                  PressScale(
                    onTap: onAskAi,
                    pressedScale: 0.94,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: p.accent.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 14,
                            color: p.accent,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            l10n.askAi,
                            style: AppTextStyles.bodySmall.copyWith(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: p.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                PressScale(
                  onTap: onTap,
                  pressedScale: 0.95,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: p.accent,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: p.accent.withValues(alpha: 0.24),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.viewJob,
                          style: AppTextStyles.bodySmall.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.north_east_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AnimatedScoreBar extends StatelessWidget {
  final String label;
  final double ratio;
  final Color color;

  const _AnimatedScoreBar({
    required this.label,
    required this.ratio,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final target = ratio.clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: target),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) {
        final pct = (value * 100).round();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  label,
                  style: AppTextStyles.bodySmall.copyWith(
                    fontSize: 11.5,
                    color: p.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '$pct%',
                  style: AppTextStyles.bodySmall.copyWith(
                    fontSize: 11.5,
                    color: color,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 5.5,
                color: color,
                backgroundColor: p.border,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SkillPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color bgColor;
  final Color fgColor;

  const _SkillPill({
    required this.label,
    required this.icon,
    required this.bgColor,
    required this.fgColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: fgColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: AppTextStyles.bodySmall.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: fgColor,
            ),
          ),
        ],
      ),
    );
  }
}
