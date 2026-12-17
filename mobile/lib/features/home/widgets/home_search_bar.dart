import 'package:flutter/material.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';

/// Rounded search field with a gradient filter button (active-filter dot).
class HomeSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool hasActiveFilters;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final VoidCallback onFilterTap;

  const HomeSearchBar({
    super.key,
    required this.controller,
    this.focusNode,
    required this.hasActiveFilters,
    this.hintText = 'Search for job or company',
    this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.onFilterTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Expanded(
          child: SnowCapOverlay(
            borderRadius: 18,
            thickness: 5.0,
            horizontalInset: 12,
            seed: 11,
            child: Container(
              height: 54,
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: p.border),
              boxShadow: [
                BoxShadow(
                  color: p.shadowColor,
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                return TextField(
                  controller: controller,
                  focusNode: focusNode,
                  textInputAction: TextInputAction.search,
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                  style: AppTextStyles.body.copyWith(
                    fontSize: 14.5,
                    color: p.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: hintText,
                    hintStyle: AppTextStyles.body.copyWith(
                      fontSize: 14.5,
                      color: p.textMuted,
                    ),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 16),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: p.textMuted,
                      size: 22,
                    ),
                    suffixIcon: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: value.text.isNotEmpty
                          ? IconButton(
                              key: const ValueKey('clear'),
                              icon: Icon(
                                Icons.close_rounded,
                                size: 20,
                                color: p.textMuted,
                              ),
                              onPressed: onClear,
                            )
                          : const SizedBox.shrink(key: ValueKey('empty')),
                    ),
                  ),
                );
              },
            ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        PressScale(
          onTap: onFilterTap,
          pressedScale: 0.92,
          child: SnowCapOverlay(
            borderRadius: 18,
            thickness: 4.0,
            horizontalInset: 8,
            seed: 23,
            child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      p.accent,
                      Color.lerp(p.accent, Colors.white, 0.16)!,
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: p.accent.withValues(alpha: 0.30),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.tune_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              Positioned(
                right: -2,
                top: -2,
                child: AnimatedScale(
                  scale: hasActiveFilters ? 1 : 0,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF6B35),
                      shape: BoxShape.circle,
                      border: Border.all(color: p.background, width: 2),
                    ),
                  ),
                ),
              ),
            ],
          ),
          ),
        ),
      ],
    );
  }
}
