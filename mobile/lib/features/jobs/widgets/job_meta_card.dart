import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../core/utils/job_formatters.dart';
import '../../../data/models/job_model.dart';

/// Modern 2x2 Bento Tile Grid showing Salary, Job Type, Experience Level,
/// and Work Mode on the Job Detail screen.
class JobMetaCard extends StatelessWidget {
  final JobModel job;

  const JobMetaCard({super.key, required this.job});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final hasSalary = job.salaryMin != null || job.salaryMax != null;
    final periodShort = switch (job.salaryPeriod?.toLowerCase()) {
      'hourly' => '/hr',
      'daily' => '/day',
      'yearly' => '/yr',
      _ => '/mo',
    };
    final salaryValue =
        hasSalary ? '${job.formattedSalary} $periodShort' : l10n.negotiable;
    final rawType = formatJobType(job.jobType) ?? 'Full-Time';
    final typeValue = switch (rawType.toLowerCase()) {
      'full-time' => l10n.t('Full-Time', 'ពេញម៉ោង'),
      'part-time' => l10n.t('Part-Time', 'ក្រៅម៉ោង'),
      'internship' => l10n.t('Internship', 'កម្មសិក្សា'),
      'contract' => l10n.t('Contract', 'កិច្ចសន្យា'),
      'freelance' => l10n.t('Freelance', 'ឯករាជ្យ'),
      _ => rawType,
    };
    final rawLevel = (job.jobLevel != null &&
            job.jobLevel!.trim().isNotEmpty &&
            job.jobLevel!.toLowerCase() != 'unknown')
        ? job.jobLevel!
        : (formatExperienceLevel(job.experienceLevel) ?? 'Entry-level');
    final levelValue = switch (rawLevel.toLowerCase()) {
      'internship' => l10n.t(rawLevel, 'កម្មសិក្សា'),
      'entry-level' || 'entry' => l10n.t(rawLevel, 'កម្រិតដំបូង'),
      'junior' => l10n.t(rawLevel, 'កម្រិតមូលដ្ឋាន'),
      'mid-level' || 'mid' => l10n.t(rawLevel, 'កម្រិតមធ្យម'),
      'senior' => l10n.t(rawLevel, 'កម្រិតជាន់ខ្ពស់'),
      'manager' => l10n.t(rawLevel, 'អ្នកគ្រប់គ្រង'),
      _ => rawLevel,
    };
    final workArrangement = formatWorkArrangement(job.workArrangement);
    final localizedWork = switch (workArrangement?.toLowerCase()) {
      'on-site' => l10n.t('On-Site', 'នៅការិយាល័យ'),
      'remote' => l10n.t('Remote', 'ពីចម្ងាយ'),
      'hybrid' => l10n.t('Hybrid', 'ចម្រុះ (Hybrid)'),
      _ => workArrangement,
    };
    final workOrSource = localizedWork ?? job.source;
    final isRemote = workArrangement == 'Remote';
    final openingsLabel = l10n.isKhmer
        ? '${job.openings} តំណែង'
        : '${job.openings} ${job.openings == 1 ? 'Position' : 'Positions'}';
    final dateLabel = (job.deadline != null && job.deadline!.isNotEmpty)
        ? l10n.deadline
        : l10n.posted;
    final dateValue = (job.deadline != null && job.deadline!.isNotEmpty)
        ? job.deadline!
        : (job.postedAt ?? 'Recently');

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _BentoMetaTile(
                label: l10n.salary,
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
                label: l10n.jobType,
                value: typeValue,
                icon: Icons.work_rounded,
                accentColor: p.accent,
                accentBg: p.accentSoft,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _BentoMetaTile(
                label: l10n.jobLevel,
                value: levelValue,
                icon: Icons.trending_up_rounded,
                accentColor: const Color(0xFF6D28D9),
                accentBg: const Color(0xFFF3F0FF),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _BentoMetaTile(
                label: workArrangement != null ? l10n.workMode : l10n.source,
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
                label: l10n.openings,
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
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 15),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: highlightBorder
              ? accentColor.withValues(alpha: 0.35)
              : p.border,
          width: highlightBorder ? 1.2 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: p.shadowColor,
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
                  color: p.isDark
                      ? accentColor.withValues(alpha: 0.18)
                      : accentBg,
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
                    color: p.textSecondary,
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
              color: highlightBorder ? accentColor : p.textPrimary,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
    );
  }
}
