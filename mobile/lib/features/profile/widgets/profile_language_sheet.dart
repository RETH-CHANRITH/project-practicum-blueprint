import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/theme_reveal_overlay.dart';
import '../providers/preferences_provider.dart';
import 'country_flag_circle.dart';

/// Refined modern Language sheet with crisp vector Cambodia & UK flags,
/// a calm live bilingual preview, and an explicit Apply button.
class ProfileLanguageSheet extends StatefulWidget {
  const ProfileLanguageSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ProfileLanguageSheet(),
    );
  }

  @override
  State<ProfileLanguageSheet> createState() => _ProfileLanguageSheetState();
}

class _ProfileLanguageSheetState extends State<ProfileLanguageSheet> {
  late String _draftCode;

  @override
  void initState() {
    super.initState();
    _draftCode = context.read<PreferencesProvider>().languageCode;
  }

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PreferencesProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF0E1626) : const Color(0xFFF3F5F9);
    final cardBg = isDark ? const Color(0xFF172236) : Colors.white;
    final subtleBg = isDark ? const Color(0xFF1E2B42) : const Color(0xFFF4F7FB);
    final primaryText =
        isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A);
    final secondaryText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final accent = prefs.accentColor;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final isKhmer = _draftCode == 'km';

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

          // Clean full-width header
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
                        isKhmer ? 'បោះបង់' : 'Cancel',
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
                  isKhmer ? 'ជ្រើសរើសភាសា' : 'Language',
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
          const SizedBox(height: 16),

          // Live bilingual preview card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Column(
                key: ValueKey(_draftCode),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CountryFlagCircle(languageCode: _draftCode, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isKhmer
                              ? 'ការងារណែនាំដោយ AI'
                              : 'AI Recommendations',
                          style: AppTextStyles.bodyMedium.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: primaryText,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          isKhmer ? 'ដាក់ពាក្យ' : 'Apply Now',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: subtleBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.search_rounded,
                          size: 16,
                          color: secondaryText,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isKhmer
                                ? 'ស្វែងរកការងារ ក្រុមហ៊ុន ជំនាញ...'
                                : 'Search jobs, companies, skills...',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 12.5,
                              color: secondaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Full-width modern flag rows (English & ភាសាខ្មែរ)
          _FlagLanguageRow(
            code: 'en',
            title: 'English',
            subtitle: 'English • International',
            selected: _draftCode == 'en',
            cardBg: cardBg,
            primaryText: primaryText,
            secondaryText: secondaryText,
            accent: accent,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _draftCode = 'en');
            },
          ),
          const SizedBox(height: 10),
          _FlagLanguageRow(
            code: 'km',
            title: 'ភាសាខ្មែរ',
            subtitle: 'Khmer • កម្ពុជា',
            selected: _draftCode == 'km',
            cardBg: cardBg,
            primaryText: primaryText,
            secondaryText: secondaryText,
            accent: accent,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _draftCode = 'km');
            },
          ),
          const SizedBox(height: 16),

          // Apply CTA with smooth right-to-left reveal transition
          PressScale(
            onTap: () async {
              final reveal = ThemeRevealOverlay.of(context);
              final changed = prefs.languageCode != _draftCode;
              HapticFeedback.lightImpact();
              Navigator.pop(context);
              if (!changed) return;
              if (reveal != null) {
                await reveal.animateThemeChange(
                  () => prefs.setLanguage(_draftCode),
                );
              } else {
                await prefs.setLanguage(_draftCode);
              }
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
                isKhmer ? 'អនុវត្តភាសាខ្មែរ' : 'Apply English',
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

class _FlagLanguageRow extends StatelessWidget {
  final String code;
  final String title;
  final String subtitle;
  final bool selected;
  final Color cardBg;
  final Color primaryText;
  final Color secondaryText;
  final Color accent;
  final bool isDark;
  final VoidCallback onTap;

  const _FlagLanguageRow({
    required this.code,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.cardBg,
    required this.primaryText,
    required this.secondaryText,
    required this.accent,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: onTap,
      pressedScale: 0.98,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: isDark ? 0.16 : 0.08)
              : cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? accent
                : (isDark
                    ? Colors.white.withValues(alpha: 0.07)
                    : Colors.black.withValues(alpha: 0.05)),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            CountryFlagCircle(languageCode: code, size: 38),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.bodyMedium.copyWith(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: primaryText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTextStyles.caption.copyWith(
                      fontSize: 12.5,
                      color: secondaryText,
                    ),
                  ),
                ],
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? accent : Colors.transparent,
                border: Border.all(
                  color: selected
                      ? accent
                      : (isDark
                          ? const Color(0xFF475569)
                          : const Color(0xFFCBD5E1)),
                  width: 1.8,
                ),
              ),
              child: selected
                  ? const Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: Colors.white,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
