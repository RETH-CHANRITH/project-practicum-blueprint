import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/press_scale.dart';
import '../providers/preferences_provider.dart';

/// Sleek Appearance customization sheet allowing the candidate to dynamically
/// switch Light/Dark Mode, Accent Color, and Font Size with live preview.
class ProfileAppearanceSheet extends StatelessWidget {
  const ProfileAppearanceSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ProfileAppearanceSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PreferencesProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = Theme.of(context).colorScheme.surface;
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final primaryText = Theme.of(context).colorScheme.onSurface;
    final secondaryText =
        isDark ? const Color(0xFF94A3B8) : AppColors.textSecondary;
    final borderColor =
        isDark ? const Color(0xFF22304A) : const Color(0xFFE6EEF8);
    final accent = prefs.accentColor;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      decoration: BoxDecoration(
        color: surface,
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
              color: isDark
                  ? const Color(0xFF334155)
                  : const Color(0xFFD9E3F0),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 14),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                  ),
                  child: Icon(
                    Icons.palette_outlined,
                    color: accent,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Appearance',
                        style: AppTextStyles.h3.copyWith(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: primaryText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Theme mode, accent color & font size',
                        style: AppTextStyles.caption.copyWith(
                          color: secondaryText,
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
                      color: isDark
                          ? const Color(0xFF1B273E)
                          : const Color(0xFFF3F6FB),
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 19,
                      color: secondaryText,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: borderColor),
          SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(20, 18, 20, bottomInset + 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Theme Mode (Light / Dark)
                Text(
                  'Theme Mode',
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: secondaryText,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _ThemeModeCard(
                        icon: Icons.light_mode_outlined,
                        label: 'Light Mode',
                        selected: !prefs.isDarkMode,
                        accent: accent,
                        bg: bg,
                        borderColor: borderColor,
                        primaryText: primaryText,
                        secondaryText: secondaryText,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          prefs.setDarkMode(false);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ThemeModeCard(
                        icon: Icons.dark_mode_outlined,
                        label: 'Dark Mode',
                        selected: prefs.isDarkMode,
                        accent: accent,
                        bg: bg,
                        borderColor: borderColor,
                        primaryText: primaryText,
                        secondaryText: secondaryText,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          prefs.setDarkMode(true);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),

                // 2. Accent Color Swatches
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Accent Color',
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: secondaryText,
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: Text(
                        prefs.accentOption.label,
                        key: ValueKey(prefs.accentOption.key),
                        style: AppTextStyles.caption.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: PreferencesProvider.accentOptions.map((opt) {
                    final selected = prefs.accentOption.key == opt.key;
                    return PressScale(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        prefs.setAccentColor(opt.key);
                      },
                      pressedScale: 0.90,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 240),
                            curve: Curves.easeOutCubic,
                            width: 46,
                            height: 46,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selected
                                    ? opt.color
                                    : Colors.transparent,
                                width: 2.2,
                              ),
                            ),
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: opt.color,
                                boxShadow: selected
                                    ? [
                                        BoxShadow(
                                          color: opt.color
                                              .withValues(alpha: 0.35),
                                          blurRadius: 10,
                                          offset: const Offset(0, 4),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: selected
                                  ? const Icon(
                                      Icons.check_rounded,
                                      size: 20,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            opt.label,
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 11,
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w500,
                              color: selected ? primaryText : secondaryText,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 22),

                // 3. Font Size Scale + Live Preview
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Font Size',
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: secondaryText,
                      ),
                    ),
                    Text(
                      '${(prefs.textScale * 100).round()}%',
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: PreferencesProvider.fontSizeOptions.map((opt) {
                    final selected = (prefs.textScale - opt.scale).abs() < 0.02;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: opt == PreferencesProvider.fontSizeOptions.last
                              ? 0
                              : 8,
                        ),
                        child: PressScale(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            prefs.setTextScale(opt.scale);
                          },
                          pressedScale: 0.94,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selected ? accent : bg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected ? accent : borderColor,
                              ),
                              boxShadow: selected
                                  ? [
                                      BoxShadow(
                                        color: accent.withValues(alpha: 0.24),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Text(
                              opt.label,
                              style: AppTextStyles.caption.copyWith(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: selected ? Colors.white : primaryText,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                // Live text preview card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Flutter Developer — Phnom Penh',
                        style: AppTextStyles.bodyMedium.copyWith(
                          fontWeight: FontWeight.w700,
                          color: primaryText,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Preview how job titles and descriptions scale across the app.',
                        style: AppTextStyles.caption.copyWith(
                          color: secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeModeCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final Color accent;
  final Color bg;
  final Color borderColor;
  final Color primaryText;
  final Color secondaryText;
  final VoidCallback onTap;

  const _ThemeModeCard({
    required this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.bg,
    required this.borderColor,
    required this.primaryText,
    required this.secondaryText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: onTap,
      pressedScale: 0.96,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.12) : bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? accent : borderColor,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 19,
              color: selected ? accent : secondaryText,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: AppTextStyles.caption.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? accent : primaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
