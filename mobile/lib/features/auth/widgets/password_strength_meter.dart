import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../models/password_strength.dart';

/// Sleek real-time password strength meter showing 4 animated bar segments,
/// tier label (`Weak` -> `Strong`), and subtle criteria pills.
class PasswordStrengthMeter extends StatelessWidget {
  final String password;

  const PasswordStrengthMeter({super.key, required this.password});

  @override
  Widget build(BuildContext context) {
    final strength = PasswordStrength.evaluate(password);
    final isVisible = strength.level != PasswordStrengthLevel.empty;

    return AnimatedSize(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: isVisible
          ? Padding(
              padding: const EdgeInsets.only(top: 10, left: 2, right: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: List.generate(4, (index) {
                            final filled = index < strength.activeSegments;
                            return Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right: index < 3 ? 6 : 0,
                                ),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeOutCubic,
                                  height: 4.5,
                                  decoration: BoxDecoration(
                                    color: filled
                                        ? strength.color
                                        : AppColors.border,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 52,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: Text(
                            strength.label,
                            key: ValueKey(strength.label),
                            textAlign: TextAlign.right,
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: strength.color,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _RequirementChip(
                        label: '8+ chars',
                        met: strength.hasMinLength,
                      ),
                      _RequirementChip(
                        label: 'A-z',
                        met: strength.hasMixedCase,
                      ),
                      _RequirementChip(
                        label: '0-9',
                        met: strength.hasDigit,
                      ),
                      _RequirementChip(
                        label: 'Symbol',
                        met: strength.hasSymbol,
                      ),
                    ],
                  ),
                ],
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

class _RequirementChip extends StatelessWidget {
  final String label;
  final bool met;

  const _RequirementChip({required this.label, required this.met});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: met ? AppColors.secondaryLight : AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: met
              ? AppColors.secondary.withValues(alpha: 0.45)
              : Colors.transparent,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            met ? Icons.check_circle_rounded : Icons.circle_outlined,
            size: 12,
            color: met ? AppColors.secondaryDark : AppColors.textMuted,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: AppTextStyles.caption.copyWith(
              fontSize: 11,
              fontWeight: met ? FontWeight.w600 : FontWeight.w500,
              color: met ? AppColors.secondaryDark : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
