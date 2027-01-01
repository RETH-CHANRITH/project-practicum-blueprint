import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/app_router.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/apply_history_item.dart';
import '../../../shared/widgets/company_avatar.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/staggered_entrance.dart';
import '../providers/apply_history_provider.dart';
import 'profile_floating_card.dart';
import 'profile_sheet_header.dart';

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
          ProfileSheetHeader(
            icon: Icons.history_rounded,
            title: context.l10n.applyHistory,
            subtitle: items.isEmpty
                ? context.l10n.t(
                    'Jobs you apply to will be tracked here',
                    'ការងារដែលអ្នកបានដាក់ពាក្យ នឹងបង្ហាញនៅទីនេះ',
                  )
                : (context.l10n.isKhmer
                      ? 'បានកត់ត្រា ${items.length} ការដាក់ពាក្យ'
                      : '${items.length} ${items.length == 1 ? 'application' : 'applications'} recorded'),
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
                      'When you confirm an application after applying to a job, it will appear here with the exact date, year, and time.',
                      'ពេលអ្នកបញ្ជាក់ថាបានដាក់ពាក្យការងារណាមួយ វានឹងបង្ហាញនៅទីនេះជាមួយថ្ងៃ ខែ ឆ្នាំ និងម៉ោង។',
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
                  return StaggeredEntrance(
                    key: ValueKey('apply_${entry.job.id}'),
                    index: index.clamp(0, 6),
                    step: const Duration(milliseconds: 50),
                    child: _ApplyHistoryCard(
                      entry: entry,
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.pushNamed(
                          context,
                          AppRouter.jobDetail,
                          arguments: entry.job,
                        );
                      },
                    ),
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

  const _ApplyHistoryCard({required this.entry, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final job = entry.job;
    final success = p.isDark
        ? const Color(0xFF34D399)
        : const Color(0xFF059669);
    final successBg = p.isDark
        ? const Color(0xFF0E2A22)
        : const Color(0xFFECFDF5);
    final company = job.company.trim();
    final source = job.source.trim();
    final subtitle = [
      if (company.isNotEmpty) company,
      if (source.isNotEmpty) source,
    ].join(' • ');

    return PressScale(
      onTap: onTap,
      pressedScale: 0.98,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: p.surfaceSubtle,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: p.border),
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  CompanyAvatar(
                    company: job.company,
                    logoUrl: job.companyLogoUrl,
                    size: 46,
                    trailingSpacing: 0,
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Text(
                      job.title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        height: 1.25,
                        color: p.textPrimary,
                      ),
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Divider(height: 1, color: p.divider),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: successBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              size: 14,
                              color: success,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              context.l10n.t('Applied', 'បានដាក់ពាក្យ'),
                              style: AppTextStyles.caption.copyWith(
                                fontSize: 11.8,
                                fontWeight: FontWeight.w800,
                                color: success,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 14,
                            color: p.textSecondary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            entry.formattedDateTime,
                            maxLines: 1,
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
