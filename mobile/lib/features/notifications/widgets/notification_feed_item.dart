import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/app_notification.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';
import 'notification_logo_badge.dart';

/// Clean, editorial notification card with zero duplicate copy:
/// bold Job Title headline, highlighted Company Name & location/status line,
/// subtle unread surface tint + left accent bar, and swipe-to-delete.
class NotificationFeedItem extends StatelessWidget {
  final AppNotification item;
  final String timeLabel;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const NotificationFeedItem({
    super.key,
    required this.item,
    required this.timeLabel,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final isApplied = item.type == AppNotificationType.applicationSubmitted;
    final accentColor = isApplied ? AppColors.success : p.accent;

    final headline = (item.jobTitle?.trim().isNotEmpty ?? false)
        ? item.jobTitle!.trim()
        : item.title;
    final company = item.companyName?.trim() ?? '';
    final location = item.job?.normalizedLocation?.trim() ??
        item.job?.location.trim() ??
        '';

    return Dismissible(
      key: ValueKey('notif_${item.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) {
        HapticFeedback.lightImpact();
        onDelete();
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 22),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: p.isDark ? 0.22 : 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.delete_outline_rounded,
              color: AppColors.error,
              size: 20,
            ),
            const SizedBox(width: 4),
            Text(
              l10n.t('Remove', 'លុប'),
              style: AppTextStyles.caption.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.error,
              ),
            ),
          ],
        ),
      ),
      child: PressScale(
        onTap: onTap,
        child: SnowCapOverlay(
          borderRadius: 20,
          thickness: 4.2,
          horizontalInset: 14,
          seed: item.id.hashCode & 0x7FFF,
          child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: !item.isRead
                ? Color.alphaBlend(
                    accentColor.withValues(alpha: p.isDark ? 0.08 : 0.04),
                    p.surface,
                  )
                : p.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: !item.isRead
                  ? accentColor.withValues(alpha: p.isDark ? 0.28 : 0.18)
                  : p.border.withValues(alpha: p.isDark ? 0.8 : 0.9),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: p.isDark ? 0.18 : 0.035),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Subtle vertical unread accent bar
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    width: !item.isRead ? 3.5 : 0,
                    color: accentColor,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          NotificationLogoBadge(notification: item, size: 46),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Top meta row: status tag + relative time
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: accentColor.withValues(
                                          alpha: p.isDark ? 0.20 : 0.11,
                                        ),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        isApplied
                                            ? l10n.t('Applied', 'បានដាក់ពាក្យ')
                                            : (item.matchPercent != null
                                                ? '${item.matchPercent}% ${l10n.t('Match', 'សមស្រប')}'
                                                : l10n.t('Match', 'សមស្រប')),
                                        style: AppTextStyles.caption.copyWith(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: accentColor,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      timeLabel,
                                      style: AppTextStyles.caption.copyWith(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w500,
                                        color: p.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),

                                // Primary bold Job Title headline
                                Text(
                                  headline,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.bodyMedium.copyWith(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    height: 1.28,
                                    letterSpacing: -0.2,
                                    color: p.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),

                                // Clean RichText subtitle (company + location/context)
                                RichText(
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  text: TextSpan(
                                    style: AppTextStyles.caption.copyWith(
                                      fontSize: 12.5,
                                      height: 1.4,
                                      color: p.textSecondary,
                                    ),
                                    children: _buildSubtitleSpans(
                                      isApplied: isApplied,
                                      company: company,
                                      location: location,
                                      isKhmer: l10n.isKhmer,
                                      primaryColor: p.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (item.job != null) ...[
                            const SizedBox(width: 6),
                            Align(
                              alignment: Alignment.center,
                              child: Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: p.textMuted.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }

  List<InlineSpan> _buildSubtitleSpans({
    required bool isApplied,
    required String company,
    required String location,
    required bool isKhmer,
    required Color primaryColor,
  }) {
    if (company.isEmpty) {
      return [TextSpan(text: item.message)];
    }

    if (isApplied) {
      return isKhmer
          ? [
              const TextSpan(text: 'បានផ្ញើពាក្យទៅកាន់ '),
              TextSpan(
                text: company,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: primaryColor,
                ),
              ),
            ]
          : [
              const TextSpan(text: 'Application sent to '),
              TextSpan(
                text: company,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: primaryColor,
                ),
              ),
            ];
    }

    return [
      TextSpan(
        text: company,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: primaryColor,
        ),
      ),
      if (location.isNotEmpty) TextSpan(text: '  •  $location'),
    ];
  }
}
