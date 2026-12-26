import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';

/// Filter pills for AI Matches (All, Strong Fit, Good Fit, Internships).
class MatchFilterChips extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelected;

  const MatchFilterChips({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  static const List<String> options = [
    'All Matches',
    'Strong Fit',
    'Good Fit',
    'Internships',
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 40,
      child: ListView.separated(
        clipBehavior: Clip.none,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final label = options[index];
          final l10n = context.l10n;
          final displayLabel = switch (label) {
            'All Matches' => l10n.allMatches,
            'Strong Fit' => l10n.strongFit,
            'Good Fit' => l10n.goodFit,
            'Internships' => l10n.t('Internships', 'កម្មសិក្សា'),
            _ => label,
          };
          final isSelected = selected == label;
          return PressScale(
            onTap: () => onSelected(label),
            pressedScale: 0.95,
            child: SnowCapOverlay(
              borderRadius: 20,
              thickness: 3.5,
              horizontalInset: 10,
              seed: 83 + index * 7,
              child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected ? p.accent : p.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? p.accent : p.border,
                ),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: p.accent.withValues(alpha: 0.22),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : [
                        BoxShadow(
                          color: p.shadowColor,
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
              ),
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 240),
                style: AppTextStyles.bodyMedium.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : p.textSecondary,
                ),
                child: Text(displayLabel),
              ),
            ),
            ),
          );
        },
      ),
    );
  }
}
