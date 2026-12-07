import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/job_formatters.dart';
import '../../core/utils/time_ago.dart';
import '../../data/models/job_model.dart';
import 'company_avatar.dart';
import 'match_gauge.dart';
import 'notched_card_surface.dart';
import 'press_scale.dart';

/// Reusable job card displayed across Home, Matching, and Bookmarks screens.
/// Displays real API company logo (when provided), clean attribute chips
/// (`Full-Time`, `On-Site`, skills/category), compensation badge, and `Apply Now`.
class JobCard extends StatelessWidget {
  final JobModel job;
  final int? matchScore;
  final bool isBookmarked;
  final VoidCallback? onTap;
  final VoidCallback? onApply;
  final VoidCallback? onBookmarkToggle;

  const JobCard({
    super.key,
    required this.job,
    this.matchScore,
    this.isBookmarked = false,
    this.onTap,
    this.onApply,
    this.onBookmarkToggle,
  });

  bool get _hasDisclosedSalary =>
      job.salaryMin != null || job.salaryMax != null;

  @override
  Widget build(BuildContext context) {
    final formattedType = formatJobType(job.jobType);
    final formattedArrangement = formatWorkArrangement(job.workArrangement);
    final formattedLevel = formatExperienceLevel(job.experienceLevel);
    final cleanCategory = cleanJobCategory(job.jobCategory);
    final skillTags = job.skills.take(2).toList();

    const double notchWidth = 148.0;
    const double notchHeight = 28.0;
    const double notchRightMargin = 32.0; // Matches cardRadius (22) + outerFillet (10)
    const double buttonWidth = 136.0;
    const double buttonHeight = 40.0;
    const double buttonRight = notchRightMargin + (notchWidth - buttonWidth) / 2; // 38.0 -> exact 6px gap on both sides

    return PressScale(
      onTap: onTap,
      pressedScale: 0.985,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: NotchedCardSurface(
                color: AppColors.surface,
                borderColor: const Color(0xFFE5ECF6),
                cardRadius: 22,
                notchWidth: notchWidth,
                notchHeight: notchHeight,
                notchRightMargin: notchRightMargin,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CompanyAvatar(
                            company: job.company,
                            logoUrl: job.companyLogoUrl,
                            size: 48,
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  job.company,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 12.5,
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  job.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.bodyMedium.copyWith(
                                    fontSize: 16,
                                    height: 1.25,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (matchScore != null) ...[
                            const SizedBox(width: 8),
                            MatchGauge(
                              score: matchScore!,
                              size: 40,
                              strokeWidth: 4,
                            ),
                          ],
                          if (onBookmarkToggle != null)
                            _BookmarkButton(
                              active: isBookmarked,
                              onTap: onBookmarkToggle!,
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: _hasDisclosedSalary
                                  ? _SalaryPill(
                                      salary: job.formattedSalary,
                                      period: switch (job.salaryPeriod?.toLowerCase()) {
                                        'hourly' => '/hr',
                                        'daily' => '/day',
                                        'yearly' => '/yr',
                                        _ => '/mo',
                                      },
                                    )
                                  : const _NegotiableSalaryPill(),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            flex: 2,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                const Icon(
                                  Icons.location_on_rounded,
                                  size: 14,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    job.location,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.right,
                                    style: AppTextStyles.caption.copyWith(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (skillTags.isNotEmpty)
                            ...skillTags.map((s) => _SkillTagChip(label: s))
                          else if (cleanCategory != null)
                            _SkillTagChip(label: cleanCategory),
                          if (formattedType != null)
                            _AttributeChip(
                              icon: Icons.work_outline_rounded,
                              label: formattedType,
                            ),
                          if (formattedArrangement != null)
                            _AttributeChip(
                              icon: formattedArrangement == 'Remote'
                                  ? Icons.wifi_rounded
                                  : Icons.place_outlined,
                              label: formattedArrangement,
                            )
                          else if (formattedLevel != null)
                            _AttributeChip(
                              icon: Icons.trending_up_rounded,
                              label: formattedLevel,
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.only(right: 184),
                        child: Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: AppColors.secondary,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${job.source}  •  ${timeAgo(job.postedAt ?? job.createdAt)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.caption.copyWith(
                                  fontSize: 12,
                                  color: AppColors.textMuted,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Protruding Apply Now ↗ pill centered symmetrically inside the concave notch
            Positioned(
              right: buttonRight,
              bottom: 0,
              child: _ApplyButton(
                width: buttonWidth,
                height: buttonHeight,
                onTap: onApply ?? onTap,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SkillTagChip extends StatelessWidget {
  final String label;

  const _SkillTagChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF5FF),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: AppTextStyles.caption.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.primary,
        ),
      ),
    );
  }
}

class _AttributeChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _AttributeChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.textSecondary),
          const SizedBox(width: 5),
          Text(
            label,
            style: AppTextStyles.caption.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _BookmarkButton extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;

  const _BookmarkButton({required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: onTap,
      pressedScale: 0.85,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 2, 0, 2),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutBack,
          transitionBuilder: (child, anim) =>
              ScaleTransition(scale: anim, child: child),
          child: Icon(
            active ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            key: ValueKey(active),
            size: 24,
            color: active ? AppColors.primary : AppColors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _SalaryPill extends StatelessWidget {
  final String salary;
  final String period;

  const _SalaryPill({
    required this.salary,
    required this.period,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFF059669).withValues(alpha: 0.25),
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.payments_rounded,
              size: 14,
              color: Color(0xFF059669),
            ),
            const SizedBox(width: 5),
            Text(
              salary,
              style: AppTextStyles.bodyMedium.copyWith(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF047857),
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(width: 2),
            Text(
              period,
              style: AppTextStyles.caption.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF059669),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NegotiableSalaryPill extends StatelessWidget {
  const _NegotiableSalaryPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.payments_outlined,
            size: 13.5,
            color: Color(0xFF475569),
          ),
          const SizedBox(width: 5),
          Text(
            'Salary Negotiable',
            style: AppTextStyles.caption.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF334155),
            ),
          ),
        ],
      ),
    );
  }
}

class _ApplyButton extends StatefulWidget {
  final double width;
  final double height;
  final VoidCallback? onTap;

  const _ApplyButton({
    this.width = 136,
    this.height = 40,
    this.onTap,
  });

  @override
  State<_ApplyButton> createState() => _ApplyButtonState();
}

class _ApplyButtonState extends State<_ApplyButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap?.call();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          width: widget.width,
          height: widget.height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0072FF), Color(0xFF1A8CFF)],
            ),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: _pressed ? 0.18 : 0.28),
                blurRadius: _pressed ? 8 : 14,
                offset: Offset(0, _pressed ? 3 : 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Apply Now',
                style: AppTextStyles.bodyMedium.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 5),
              AnimatedSlide(
                offset: _pressed ? const Offset(0.14, -0.14) : Offset.zero,
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOutCubic,
                child: const Icon(
                  Icons.north_east_rounded,
                  size: 15,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
