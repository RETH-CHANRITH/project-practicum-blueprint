import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Unified theme-aware color tokens so every screen and widget adapts cleanly
/// to Light Mode, Dark Mode, and the user's chosen Accent Color.
class AppThemePalette {
  final bool isDark;
  final Color accent;
  final Color background;
  final Color surface;
  final Color surfaceSubtle;
  final Color chipBg;
  final Color border;
  final Color divider;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color shadowColor;

  /// Soft translucent tint of the active accent color for icon pills and badges.
  Color get accentSoft => accent.withValues(alpha: isDark ? 0.18 : 0.10);

  /// Alias for subtle elevated surfaces (inputs, secondary chips, map backing).
  Color get surfaceElevated => surfaceSubtle;

  const AppThemePalette({
    required this.isDark,
    required this.accent,
    required this.background,
    required this.surface,
    required this.surfaceSubtle,
    required this.chipBg,
    required this.border,
    required this.divider,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.shadowColor,
  });

  factory AppThemePalette.of(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;

    if (isDark) {
      return AppThemePalette(
        isDark: true,
        accent: accent,
        background: const Color(0xFF0B1220),
        surface: const Color(0xFF141E30),
        surfaceSubtle: const Color(0xFF1B273E),
        chipBg: const Color(0xFF1E2B42),
        border: const Color(0xFF23324D),
        divider: const Color(0xFF1F2D45),
        textPrimary: const Color(0xFFF1F5F9),
        textSecondary: const Color(0xFF94A3B8),
        textMuted: const Color(0xFF64748B),
        shadowColor: Colors.black.withValues(alpha: 0.30),
      );
    }

    return AppThemePalette(
      isDark: false,
      accent: accent,
      background: AppColors.background,
      surface: AppColors.surface,
      surfaceSubtle: const Color(0xFFF3F6FB),
      chipBg: const Color(0xFFF1F5F9),
      border: const Color(0xFFE6EEF8),
      divider: const Color(0xFFEEF2F8),
      textPrimary: AppColors.textPrimary,
      textSecondary: AppColors.textSecondary,
      textMuted: AppColors.textMuted,
      shadowColor: const Color(0xFF0F172A).withValues(alpha: 0.05),
    );
  }
}

extension AppThemePaletteContext on BuildContext {
  AppThemePalette get palette => AppThemePalette.of(this);
}
