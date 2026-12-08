import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/theme_reveal_overlay.dart';
import '../providers/preferences_provider.dart';

/// Refined iOS-native Theme picker with side-by-side Light & Dark miniature
/// app previews so the user sees each theme before tapping Apply.
class ProfileThemeSheet extends StatefulWidget {
  const ProfileThemeSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ProfileThemeSheet(),
    );
  }

  @override
  State<ProfileThemeSheet> createState() => _ProfileThemeSheetState();
}

class _ProfileThemeSheetState extends State<ProfileThemeSheet> {
  late bool _draftDark;

  @override
  void initState() {
    super.initState();
    _draftDark = context.read<PreferencesProvider>().isDarkMode;
  }

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PreferencesProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF0E1626) : const Color(0xFFF3F5F9);
    final cardBg = isDark ? const Color(0xFF172236) : Colors.white;
    final primaryText =
        isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A);
    final secondaryText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final accent = prefs.accentColor;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 10, 20, bottomInset + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 4.5,
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.20)
                  : Colors.black.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 12),

          // Full-width header (Cancel | Theme)
          SizedBox(
            width: double.infinity,
            height: 36,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  left: 0,
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 6,
                      ),
                      child: Text(
                        context.l10n.cancel,
                        style: AppTextStyles.bodyMedium.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: secondaryText,
                        ),
                      ),
                    ),
                  ),
                ),
                Text(
                  context.l10n.appearance,
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: primaryText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Side-by-side miniature Light & Dark app mockup cards
          Row(
            children: [
              Expanded(
                child: _ThemeMockupOption(
                  label: context.l10n.light,
                  icon: Icons.light_mode_outlined,
                  isDarkPreview: false,
                  selected: !_draftDark,
                  accent: accent,
                  cardBg: cardBg,
                  primaryText: primaryText,
                  secondaryText: secondaryText,
                  sheetIsDark: isDark,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _draftDark = false);
                  },
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _ThemeMockupOption(
                  label: context.l10n.dark,
                  icon: Icons.dark_mode_outlined,
                  isDarkPreview: true,
                  selected: _draftDark,
                  accent: accent,
                  cardBg: cardBg,
                  primaryText: primaryText,
                  secondaryText: secondaryText,
                  sheetIsDark: isDark,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _draftDark = true);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Apply CTA — closes sheet then sweeps new theme from top-left to right
          PressScale(
            onTap: () {
              HapticFeedback.lightImpact();
              final reveal = ThemeRevealOverlay.of(context);
              final targetDark = _draftDark;
              final changed = targetDark != prefs.isDarkMode;
              Navigator.pop(context);
              if (!changed) return;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (reveal != null) {
                  reveal.animateThemeChange(
                    () => prefs.setDarkMode(targetDark),
                  );
                } else {
                  prefs.setDarkMode(targetDark);
                }
              });
            },
            pressedScale: 0.98,
            child: Container(
              width: double.infinity,
              height: 52,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.28),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Text(
                _draftDark
                    ? context.l10n.applyDarkMode
                    : context.l10n.applyLightMode,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeMockupOption extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isDarkPreview;
  final bool selected;
  final Color accent;
  final Color cardBg;
  final Color primaryText;
  final Color secondaryText;
  final bool sheetIsDark;
  final VoidCallback onTap;

  const _ThemeMockupOption({
    required this.label,
    required this.icon,
    required this.isDarkPreview,
    required this.selected,
    required this.accent,
    required this.cardBg,
    required this.primaryText,
    required this.secondaryText,
    required this.sheetIsDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final mockBg =
        isDarkPreview ? const Color(0xFF0B1220) : const Color(0xFFF4F7FB);
    final mockCard =
        isDarkPreview ? const Color(0xFF172236) : Colors.white;
    final mockLine1 =
        isDarkPreview ? const Color(0xFF334155) : const Color(0xFFD5DFEC);
    final mockLine2 =
        isDarkPreview ? const Color(0xFF233047) : const Color(0xFFE7EEF7);

    return PressScale(
      onTap: onTap,
      pressedScale: 0.96,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? accent
                : (sheetIsDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.06)),
            width: selected ? 2 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.20),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Column(
          children: [
            // Miniature phone screen preview
            Container(
              width: double.infinity,
              height: 112,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: mockBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDarkPreview
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.05),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Mini top bar
                  Row(
                    children: [
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Container(
                          height: 7,
                          decoration: BoxDecoration(
                            color: mockLine1,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Mini job card 1
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: mockCard,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 64,
                          height: 6,
                          decoration: BoxDecoration(
                            color: mockLine1,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 5,
                                decoration: BoxDecoration(
                                  color: mockLine2,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              width: 24,
                              height: 9,
                              decoration: BoxDecoration(
                                color: accent,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  // Mini bottom nav bar
                  Center(
                    child: Container(
                      width: 66,
                      height: 8,
                      decoration: BoxDecoration(
                        color: mockCard,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Label + radio check row
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected ? accent : secondaryText,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: selected ? primaryText : secondaryText,
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? accent : Colors.transparent,
                    border: Border.all(
                      color: selected
                          ? accent
                          : (sheetIsDark
                              ? const Color(0xFF475569)
                              : const Color(0xFFCBD5E1)),
                      width: 1.6,
                    ),
                  ),
                  child: selected
                      ? const Icon(
                          Icons.check_rounded,
                          size: 12,
                          color: Colors.white,
                        )
                      : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
