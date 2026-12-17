import 'package:flutter/material.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';

/// Horizontal source filter pills (All Jobs, JobNet, ...) with animated selection.
class HomeSourceChips extends StatelessWidget {
  final List<String> sources;
  final String selected;
  final ValueChanged<String> onSelected;

  const HomeSourceChips({
    super.key,
    required this.sources,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 42,
      child: ListView.separated(
        clipBehavior: Clip.none,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: sources.length,
        separatorBuilder: (context, index) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final source = sources[index];
          final isSelected = selected == source;
          return PressScale(
            onTap: () => onSelected(source),
            pressedScale: 0.95,
            child: SnowCapOverlay(
              borderRadius: 21,
              thickness: 3.6,
              horizontalInset: 10,
              seed: 31 + index * 7,
              child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected ? p.accent : p.surface,
                borderRadius: BorderRadius.circular(21),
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
                duration: const Duration(milliseconds: 260),
                style: AppTextStyles.bodyMedium.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : p.textSecondary,
                ),
                child: Text(source == 'All' ? 'All Jobs' : source),
              ),
            ),
            ),
          );
        },
      ),
    );
  }
}
