import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/press_scale.dart';

/// Three clean side-by-side stat cards below the Profile hero header:
/// Skills, AI Matches, and Saved Jobs with smooth count-up animations.
class ProfileStatsBar extends StatelessWidget {
  final int skillsCount;
  final int matchesCount;
  final int savedCount;
  final VoidCallback? onSkillsTap;
  final VoidCallback? onMatchesTap;
  final VoidCallback? onSavedTap;

  const ProfileStatsBar({
    super.key,
    required this.skillsCount,
    required this.matchesCount,
    required this.savedCount,
    this.onSkillsTap,
    this.onMatchesTap,
    this.onSavedTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Expanded(
            child: _StatCard(
              value: skillsCount,
              label: l10n.skills,
              icon: Icons.workspace_premium_outlined,
              accent: AppColors.primary,
              tintBg: const Color(0xFFEFF5FF),
              onTap: onSkillsTap,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatCard(
              value: matchesCount,
              label: l10n.aiMatches,
              icon: Icons.auto_awesome_outlined,
              accent: AppColors.primary,
              tintBg: const Color(0xFFEFF5FF),
              onTap: onMatchesTap,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatCard(
              value: savedCount,
              label: l10n.saved,
              icon: Icons.favorite_border_rounded,
              accent: AppColors.primary,
              tintBg: const Color(0xFFEFF5FF),
              onTap: onSavedTap,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final int value;
  final String label;
  final IconData icon;
  final Color accent;
  final Color tintBg;
  final VoidCallback? onTap;

  const _StatCard({
    required this.value,
    required this.label,
    required this.icon,
    required this.accent,
    required this.tintBg,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final themeAccent = Theme.of(context).colorScheme.primary;
    final surfaceColor = Theme.of(context).colorScheme.surface;
    final primaryText = Theme.of(context).colorScheme.onSurface;
    final secondaryText =
        isDark ? const Color(0xFF94A3B8) : AppColors.textSecondary;
    final resolvedAccent = themeAccent;
    final resolvedBg = themeAccent.withValues(alpha: isDark ? 0.18 : 0.10);

    return PressScale(
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap!();
            },
      pressedScale: 0.95,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? const Color(0xFF22304A) : const Color(0xFFEBF0F8),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.04),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: resolvedBg,
              ),
              child: Icon(icon, size: 17, color: resolvedAccent),
            ),
            const SizedBox(height: 8),
            TweenAnimationBuilder<int>(
              tween: IntTween(begin: 0, end: value),
              duration: const Duration(milliseconds: 520),
              curve: Curves.easeOutCubic,
              builder: (context, animatedValue, _) => Text(
                '$animatedValue',
                style: AppTextStyles.h3.copyWith(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: primaryText,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: secondaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
