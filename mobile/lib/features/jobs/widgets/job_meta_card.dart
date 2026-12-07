import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/job_formatters.dart';
import '../../../data/models/job_model.dart';

/// Modern 2x2 Bento Tile Grid showing Salary, Job Type, Experience Level,
/// and Work Mode on the Job Detail screen.
class JobMetaCard extends StatelessWidget {
  final JobModel job;

  const JobMetaCard({super.key, required this.job});

  @override
  Widget build(BuildContext context) {
    final hasSalary = job.salaryMin != null || job.salaryMax != null;
    final periodShort = switch (job.salaryPeriod?.toLowerCase()) {
      'hourly' => '/hr',
      'daily' => '/day',
      'yearly' => '/yr',
      _ => '/mo',
    };
    final salaryValue =
        hasSalary ? '${job.formattedSalary} $periodShort' : 'Negotiable';
    final typeValue = formatJobType(job.jobType) ?? 'Full-Time';
    final levelValue = (job.jobLevel != null &&
            job.jobLevel!.trim().isNotEmpty &&
            job.jobLevel!.toLowerCase() != 'unknown')
        ? job.jobLevel!
        : (formatExperienceLevel(job.experienceLevel) ?? 'Entry-level');
    final workArrangement = formatWorkArrangement(job.workArrangement);
    final workOrSource = workArrangement ?? job.source;
    final isRemote = workArrangement == 'Remote';
    final openingsLabel =
        '${job.openings} ${job.openings == 1 ? 'Position' : 'Positions'}';
    final dateLabel = (job.deadline != null && job.deadline!.isNotEmpty)
        ? 'DEADLINE'
        : 'POSTED';
    final dateValue = (job.deadline != null && job.deadline!.isNotEmpty)
        ? job.deadline!
        : (job.postedAt ?? 'Recently');

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _BentoMetaTile(
                label: 'SALARY',
                value: salaryValue,
                icon: Icons.payments_rounded,
                accentColor: const Color(0xFF059669),
                accentBg: const Color(0xFFECFDF5),
                highlightBorder: hasSalary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _BentoMetaTile(
                label: 'JOB TYPE',
                value: typeValue,
                icon: Icons.work_rounded,
                accentColor: AppColors.primary,
                accentBg: const Color(0xFFEEF5FF),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _BentoMetaTile(
                label: 'JOB LEVEL',
                value: levelValue,
                icon: Icons.trending_up_rounded,
                accentColor: const Color(0xFF6D28D9),
                accentBg: const Color(0xFFF3F0FF),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _BentoMetaTile(
                label: workArrangement != null ? 'WORK MODE' : 'SOURCE',
                value: workOrSource,
                icon: isRemote
                    ? Icons.wifi_rounded
                    : Icons.apartment_rounded,
                accentColor: isRemote
                    ? const Color(0xFF059669)
                    : const Color(0xFF0284C7),
                accentBg: isRemote
                    ? const Color(0xFFECFDF5)
                    : const Color(0xFFF0F9FF),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _BentoMetaTile(
                label: 'OPENINGS',
                value: openingsLabel,
                icon: Icons.people_alt_rounded,
                accentColor: const Color(0xFFD97706),
                accentBg: const Color(0xFFFFFBEB),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _BentoMetaTile(
                label: dateLabel,
                value: dateValue,
                icon: Icons.calendar_today_rounded,
                accentColor: const Color(0xFF2563EB),
                accentBg: const Color(0xFFEFF6FF),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _BentoMetaTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color accentColor;
  final Color accentBg;
  final bool highlightBorder;

  const _BentoMetaTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.accentColor,
    required this.accentBg,
    this.highlightBorder = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: highlightBorder
              ? accentColor.withValues(alpha: 0.28)
              : const Color(0xFFE8EFF7),
          width: highlightBorder ? 1.2 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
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
                  color: accentBg,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 17, color: accentColor),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.body.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: highlightBorder ? accentColor : AppColors.textPrimary,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
    );
  }
}
