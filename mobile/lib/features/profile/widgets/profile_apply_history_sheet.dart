import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/apply_history_item.dart';
import '../../../shared/widgets/company_avatar.dart';
import '../../../shared/widgets/press_scale.dart';
import '../providers/apply_history_provider.dart';
import 'profile_floating_card.dart';

/// Premium modal bottom sheet showing all jobs the user previously applied to,
/// with exact date, year, and time stamps (e.g. "Dec 8, 2026 • 03:50 AM").
class ProfileApplyHistorySheet extends StatelessWidget {
  const ProfileApplyHistorySheet({super.key});

  static Future<void> show(BuildContext context) {
    return showProfileFloatingCard<void>(
      context: context,
      barrierLabel: 'Apply History',
      builder: (_) => const ProfileApplyHistorySheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final history = context.watch<ApplyHistoryProvider>();
    final items = history.items;
    final maxHeight = MediaQuery.of(context).size.height * 0.84;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: p.border,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.accentSoft,
                  ),
                  child: Icon(
                    Icons.history_rounded,
                    color: p.accent,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.applyHistory,
                        style: AppTextStyles.h3.copyWith(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        items.isEmpty
                            ? context.l10n.t(
                                'Jobs you apply to will be tracked here',
                                'ការងារដែលអ្នកបានដាក់ពាក្យ នឹងបង្ហាញនៅទីនេះ',
                              )
                            : (context.l10n.isKhmer
                                ? 'បានកត់ត្រា ${items.length} ការដាក់ពាក្យ'
                                : '${items.length} ${items.length == 1 ? 'application' : 'applications'} recorded'),
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                PressScale(
                  onTap: () => Navigator.pop(context),
                  pressedScale: 0.90,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.surfaceSubtle,
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 19,
                      color: p.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: p.divider),
          if (items.isEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(28, 36, 28, bottomInset + 38),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.accentSoft,
                    ),
                    child: Icon(
                      Icons.work_history_outlined,
                      size: 32,
                      color: p.accent,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    context.l10n.t(
                      'No Applications Yet',
                      'មិនទាន់មានប្រវត្តិដាក់ពាក្យ',
                    ),
                    style: AppTextStyles.h3.copyWith(
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    context.l10n.t(
                      'When you tap Apply Now on a job, it will appear here with the exact date, year, and time.',
                      'ពេលអ្នកចុច «ដាក់ពាក្យឥឡូវ» លើការងារណាមួយ វានឹងបង្ហាញនៅទីនេះជាមួយថ្ងៃ ខែ ឆ្នាំ និងម៉ោង។',
                    ),
                    textAlign: TextAlign.center,
                    style: AppTextStyles.body.copyWith(
                      color: p.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset + 24),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final entry = items[index];
                  return _ApplyHistoryCard(
                    entry: entry,
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.pushNamed(
                        context,
                        AppRouter.jobDetail,
                        arguments: entry.job,
                      );
                    },
                    onRemove: () {
                      HapticFeedback.selectionClick();
                      history.removeEntry(entry.job.id);
                    },
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _ApplyHistoryCard extends StatelessWidget {
  final ApplyHistoryItem entry;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const _ApplyHistoryCard({
    required this.entry,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final job = entry.job;
    return PressScale(
      onTap: onTap,
      pressedScale: 0.98,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.surfaceSubtle,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: p.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CompanyAvatar(
                  company: job.company,
                  logoUrl: job.companyLogoUrl,
                  size: 44,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        job.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodyMedium.copyWith(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${job.company} • ${job.source}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onRemove,
                  tooltip: 'Remove from history',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 17,
                    color: p.textSecondary.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.isDark
                        ? const Color(0xFF0E2A22)
                        : const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 13,
                        color: p.isDark
                            ? const Color(0xFF34D399)
                            : const Color(0xFF10B981),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        context.l10n.t('Applied', 'បានដាក់ពាក្យ'),
                        style: AppTextStyles.caption.copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: p.isDark
                              ? const Color(0xFF34D399)
                              : const Color(0xFF047857),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Icon(
                  Icons.schedule_rounded,
                  size: 14,
                  color: p.textSecondary,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    entry.formattedDateTime,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: p.textSecondary,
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
