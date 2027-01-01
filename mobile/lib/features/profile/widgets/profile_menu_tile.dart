import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';

/// Rounded pill-card menu row for ProfileScreen matching the clean stacked
/// icon + title + circular chevron pattern from the reference design.
class ProfileMenuTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? badgeText;
  final bool isDestructive;
  final Widget? trailing;
  final VoidCallback? onTap;

  const ProfileMenuTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.badgeText,
    this.isDestructive = false,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final surfaceColor = Theme.of(context).colorScheme.surface;
    final primaryText = Theme.of(context).colorScheme.onSurface;
    final secondaryText = isDark
        ? const Color(0xFF94A3B8)
        : AppColors.textSecondary;
    final iconColor = isDestructive ? AppColors.error : accent;
    final iconBg = isDestructive
        ? AppColors.error.withValues(alpha: isDark ? 0.16 : 0.10)
        : accent.withValues(alpha: isDark ? 0.18 : 0.10);
    final chevronBg = isDestructive
        ? AppColors.error.withValues(alpha: isDark ? 0.14 : 0.08)
        : (isDark ? const Color(0xFF1B273E) : const Color(0xFFF3F6FB));
    final borderColor = isDestructive
        ? AppColors.error.withValues(alpha: isDark ? 0.25 : 0.14)
        : (isDark ? const Color(0xFF22304A) : const Color(0xFFEBF0F8));

    return PressScale(
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap!();
            },
      pressedScale: 0.975,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SnowCapOverlay(
          borderRadius: 20,
          thickness: 4.4,
          horizontalInset: 14,
          seed: title.hashCode & 0x7FFF,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11.5),
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderColor),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.035),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: iconBg,
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(scale: animation, child: child),
                    ),
                    child: Icon(
                      icon,
                      key: ValueKey(icon.codePoint),
                      color: iconColor,
                      size: 21,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.bodyMedium.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: isDestructive
                                    ? AppColors.error
                                    : primaryText,
                              ),
                            ),
                          ),
                          if (badgeText != null && badgeText!.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 240),
                              child: Container(
                                key: ValueKey(badgeText),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  badgeText!,
                                  style: AppTextStyles.caption.copyWith(
                                    color: accent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          layoutBuilder: (currentChild, previousChildren) =>
                              Stack(
                                alignment: Alignment.centerLeft,
                                children: [...previousChildren, ?currentChild],
                              ),
                          child: Text(
                            subtitle!.trim(),
                            key: ValueKey(subtitle!.trim()),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption.copyWith(
                              color: secondaryText,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                trailing ??
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: chevronBg,
                      ),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        color: isDestructive
                            ? AppColors.error.withValues(alpha: 0.85)
                            : secondaryText,
                        size: 20,
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
