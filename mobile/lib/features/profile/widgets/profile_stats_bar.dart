import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';

/// Three refined, executive-grade stat cards below the Profile hero header:
/// Skills, AI Matches, and Saved Jobs — strictly aligned to the user's active
/// Accent Color with smooth count-up animations, subtle ambient sheen, and
/// crisp tappable affordances.
class ProfileStatsBar extends StatelessWidget {
  final int skillsCount;
  final int matchesCount;
  final int savedCount;
  final int animationTrigger;
  final VoidCallback? onSkillsTap;
  final VoidCallback? onMatchesTap;
  final VoidCallback? onSavedTap;

  const ProfileStatsBar({
    super.key,
    required this.skillsCount,
    required this.matchesCount,
    required this.savedCount,
    this.animationTrigger = 0,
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
              isHighlighted: false,
              animationTrigger: animationTrigger,
              staggerMs: 0,
              onTap: onSkillsTap,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatCard(
              value: matchesCount,
              label: l10n.aiMatches,
              icon: Icons.auto_awesome_outlined,
              isHighlighted: true,
              animationTrigger: animationTrigger,
              staggerMs: 70,
              onTap: onMatchesTap,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatCard(
              value: savedCount,
              label: l10n.saved,
              icon: Icons.favorite_border_rounded,
              isHighlighted: false,
              animationTrigger: animationTrigger,
              staggerMs: 140,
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
  final bool isHighlighted;
  final int animationTrigger;
  final int staggerMs;
  final VoidCallback? onTap;

  const _StatCard({
    required this.value,
    required this.label,
    required this.icon,
    required this.isHighlighted,
    required this.animationTrigger,
    required this.staggerMs,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final accent = p.accent;
    final hasValue = value > 0;

    final cardGradient = p.isDark
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isHighlighted
                ? [Color.lerp(p.surface, accent, 0.14)!, p.surface]
                : [Color.lerp(p.surface, Colors.white, 0.03)!, p.surface],
          )
        : LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isHighlighted
                ? [Color.lerp(Colors.white, accent, 0.06)!, Colors.white]
                : const [Colors.white, Color(0xFFFAFBFD)],
          );

    final borderColor = isHighlighted
        ? accent.withValues(alpha: p.isDark ? 0.36 : 0.24)
        : (p.isDark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFE7EDF6));

    return PressScale(
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap!();
            },
      pressedScale: 0.95,
      child: SnowCapOverlay(
        borderRadius: 20,
        thickness: 4.2,
        horizontalInset: 12,
        seed: 17 + staggerMs,
        child: Container(
          decoration: BoxDecoration(
            gradient: cardGradient,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor, width: 1.0),
            boxShadow: [
              BoxShadow(
                color: (isHighlighted ? accent : Colors.black).withValues(
                  alpha: p.isDark
                      ? (isHighlighted ? 0.14 : 0.26)
                      : (isHighlighted ? 0.08 : 0.045),
                ),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(19),
            child: Stack(
              children: [
                // Subtle top-right ambient accent mist for studio depth
                Positioned(
                  top: -22,
                  right: -22,
                  child: IgnorePointer(
                    child: Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            accent.withValues(
                              alpha: isHighlighted
                                  ? (p.isDark ? 0.22 : 0.13)
                                  : (p.isDark ? 0.10 : 0.06),
                            ),
                            accent.withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Top row: rounded-square icon badge + subtle arrow affordance
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              color: accent.withValues(
                                alpha: p.isDark ? 0.20 : 0.11,
                              ),
                              border: Border.all(
                                color: accent.withValues(
                                  alpha: p.isDark ? 0.28 : 0.16,
                                ),
                                width: 0.8,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Icon(icon, size: 16.5, color: accent),
                          ),
                          Icon(
                            Icons.north_east_rounded,
                            size: 13.5,
                            color: isHighlighted
                                ? accent.withValues(alpha: 0.80)
                                : p.textMuted.withValues(alpha: 0.65),
                          ),
                        ],
                      ),
                      const SizedBox(height: 11),
                      // Centered dynamic roll-up metric counter (re-animates on tab entry & updates)
                      TweenAnimationBuilder<double>(
                        key: ValueKey('stat_${animationTrigger}_$value'),
                        tween: Tween<double>(begin: 0.0, end: 1.0),
                        duration: Duration(milliseconds: 620 + staggerMs),
                        curve: const Cubic(0.16, 1.0, 0.30, 1.0),
                        builder: (context, progress, _) {
                          final displayNum = (value * progress).round();
                          final scale = 0.86 + (0.14 * progress);
                          return Transform.scale(
                            scale: scale,
                            child: Opacity(
                              opacity: (0.35 + 0.65 * progress).clamp(0.0, 1.0),
                              child: Text(
                                '$displayNum',
                                textAlign: TextAlign.center,
                                style: AppTextStyles.h2.copyWith(
                                  fontSize: 24,
                                  height: 1.05,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.6,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                  color: p.textPrimary,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 4),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.1,
                          color: p.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Centered hairline accent indicator bar
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        width: hasValue ? 24 : 10,
                        height: 2.5,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: hasValue
                              ? accent.withValues(
                                  alpha: isHighlighted ? 0.95 : 0.60,
                                )
                              : p.border,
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
    );
  }
}
