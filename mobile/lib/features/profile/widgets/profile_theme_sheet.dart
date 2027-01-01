import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/theme_reveal_overlay.dart';
import '../providers/preferences_provider.dart';
import 'profile_floating_card.dart';

/// Refined iOS-native Appearance picker with Light, Dark, and System
/// (auto-follows device & scheduled sunset/sunrise) miniature app previews.
class ProfileThemeSheet extends StatefulWidget {
  const ProfileThemeSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showProfileFloatingCard<void>(
      context: context,
      barrierLabel: 'Appearance',
      builder: (_) => const ProfileThemeSheet(),
    );
  }

  @override
  State<ProfileThemeSheet> createState() => _ProfileThemeSheetState();
}

class _ProfileThemeSheetState extends State<ProfileThemeSheet> {
  late ThemeMode _draftMode;

  @override
  void initState() {
    super.initState();
    _draftMode = context.read<PreferencesProvider>().themeMode;
  }

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PreferencesProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF0E1626) : const Color(0xFFF3F5F9);
    final cardBg = isDark ? const Color(0xFF172236) : Colors.white;
    final primaryText = isDark
        ? const Color(0xFFF1F5F9)
        : const Color(0xFF0F172A);
    final secondaryText = isDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);
    final accent = prefs.accentColor;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    final applyLabel = switch (_draftMode) {
      ThemeMode.dark => context.l10n.applyDarkMode,
      ThemeMode.system => context.l10n.t(
        'Use Auto (Cambodia Time)',
        'ប្រើស្វ័យប្រវត្តិ (ម៉ោងកម្ពុជា)',
      ),
      ThemeMode.light => context.l10n.applyLightMode,
    };

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(18, 10, 18, bottomInset + 20),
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

          // Full-width header (Cancel | Appearance)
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

          // 3 side-by-side miniature app mockup cards: Light | Dark | System
          Row(
            children: [
              Expanded(
                child: _ThemeMockupOption(
                  label: context.l10n.light,
                  icon: Icons.light_mode_outlined,
                  previewMode: ThemeMode.light,
                  selected: _draftMode == ThemeMode.light,
                  accent: accent,
                  cardBg: cardBg,
                  primaryText: primaryText,
                  secondaryText: secondaryText,
                  sheetIsDark: isDark,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _draftMode = ThemeMode.light);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ThemeMockupOption(
                  label: context.l10n.dark,
                  icon: Icons.dark_mode_outlined,
                  previewMode: ThemeMode.dark,
                  selected: _draftMode == ThemeMode.dark,
                  accent: accent,
                  cardBg: cardBg,
                  primaryText: primaryText,
                  secondaryText: secondaryText,
                  sheetIsDark: isDark,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _draftMode = ThemeMode.dark);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ThemeMockupOption(
                  label: context.l10n.t('Auto', 'ស្វ័យប្រវត្តិ'),
                  icon: Icons.brightness_auto_rounded,
                  previewMode: ThemeMode.system,
                  selected: _draftMode == ThemeMode.system,
                  accent: accent,
                  cardBg: cardBg,
                  primaryText: primaryText,
                  secondaryText: secondaryText,
                  sheetIsDark: isDark,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _draftMode = ThemeMode.system);
                  },
                ),
              ),
            ],
          ),

          // Subtle dynamic live status pill explaining the selected mode
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            child: Container(
              key: ValueKey('${_draftMode.name}_${context.l10n.isKhmer}'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    switch (_draftMode) {
                      ThemeMode.dark => Icons.dark_mode_rounded,
                      ThemeMode.system => Icons.schedule_rounded,
                      ThemeMode.light => Icons.light_mode_rounded,
                    },
                    size: 13.5,
                    color: accent,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      switch (_draftMode) {
                        ThemeMode.dark => context.l10n.t(
                          'Deep obsidian dark mode for night comfort',
                          'ផ្ទៃងងឹតជួយការពារភ្នែកពេលយប់',
                        ),
                        ThemeMode.system =>
                          PreferencesProvider.isCambodiaNight()
                              ? context.l10n.t(
                                  'Cambodia ICT • Currently Dark (6 PM – 6 AM)',
                                  'ម៉ោងកម្ពុជា • ផ្ទៃងងឹត (6ល្ងាច – 6ព្រឹក)',
                                )
                              : context.l10n.t(
                                  'Cambodia ICT • Currently Light (6 AM – 6 PM)',
                                  'ម៉ោងកម្ពុជា • ផ្ទៃភ្លឺ (6ព្រឹក – 6ល្ងាច)',
                                ),
                        ThemeMode.light => context.l10n.t(
                          'Crisp bright daylight appearance',
                          'ផ្ទៃភ្លឺច្បាស់ល្អសម្រាប់ពេលថ្ងៃ',
                        ),
                      },
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Apply CTA — closes card cleanly, then sweeps new theme smoothly across screen
          PressScale(
            onTap: () {
              HapticFeedback.lightImpact();
              final reveal = ThemeRevealOverlay.of(context);
              final targetMode = _draftMode;
              final changed = targetMode != prefs.themeMode;
              Navigator.pop(context);
              if (!changed) return;
              if (reveal != null) {
                reveal.animateAfterModalDismiss(
                  () => prefs.setThemeMode(targetMode),
                );
              } else {
                prefs.setThemeMode(targetMode);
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
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Text(
                  applyLabel,
                  key: ValueKey(applyLabel),
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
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
  final ThemeMode previewMode;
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
    required this.previewMode,
    required this.selected,
    required this.accent,
    required this.cardBg,
    required this.primaryText,
    required this.secondaryText,
    required this.sheetIsDark,
    required this.onTap,
  });

  Widget _buildMiniScreen({required bool dark}) {
    final mockBg = dark ? const Color(0xFF0B1220) : const Color(0xFFF4F7FB);
    final mockCard = dark ? const Color(0xFF172236) : Colors.white;
    final mockLine1 = dark ? const Color(0xFF334155) : const Color(0xFFD5DFEC);
    final mockLine2 = dark ? const Color(0xFF233047) : const Color(0xFFE7EEF7);

    return Container(
      width: double.infinity,
      height: 98,
      padding: const EdgeInsets.all(8),
      color: mockBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Container(
                  height: 5.5,
                  decoration: BoxDecoration(
                    color: mockLine1,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(6.5),
            decoration: BoxDecoration(
              color: mockCard,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: mockLine1,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 4.5),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 4.5,
                        decoration: BoxDecoration(
                          color: mockLine2,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 18,
                      height: 7.5,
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
          Center(
            child: Container(
              width: 48,
              height: 6.5,
              decoration: BoxDecoration(
                color: mockCard,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreview() {
    final borderColor = previewMode == ThemeMode.dark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.05);

    if (previewMode != ThemeMode.system) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: borderColor),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: _buildMiniScreen(dark: previewMode == ThemeMode.dark),
          ),
        ),
      );
    }

    // Half-Light / Half-Dark split preview for System mode
    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: Container(
        height: 98,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: sheetIsDark
                ? Colors.white.withValues(alpha: 0.09)
                : Colors.black.withValues(alpha: 0.07),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildMiniScreen(dark: false),
              Align(
                alignment: Alignment.centerRight,
                child: ClipRect(
                  child: Align(
                    alignment: Alignment.centerRight,
                    widthFactor: 0.5,
                    child: _buildMiniScreen(dark: true),
                  ),
                ),
              ),
              Center(
                child: Container(
                  width: 1.2,
                  color: accent.withValues(alpha: 0.45),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: onTap,
      pressedScale: 0.95,
      child: AnimatedScale(
        scale: selected ? 1.03 : 0.985,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutBack,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.fromLTRB(9, 9, 9, 11),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(18),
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
                      color: accent.withValues(alpha: 0.22),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: [
              _buildPreview(),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 14,
                    color: selected ? accent : secondaryText,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: selected ? primaryText : secondaryText,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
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
                child: AnimatedScale(
                  scale: selected ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutBack,
                  child: const Icon(
                    Icons.check_rounded,
                    size: 12,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
