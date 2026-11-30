import 'package:flutter/material.dart';

/// Design tokens and color palette for JobMatch Cambodia.
class AppColors {
  // Brand Colors
  static const Color primary = Color(0xFF0072FF); // Primary Logo Blue
  static const Color primaryDark = Color(0xFF0056BF);
  static const Color primaryLight = Color(0xFFE5F1FF);

  static const Color secondary = Color(0xFF00D26A); // Success / Match Green
  static const Color secondaryDark = Color(0xFF00A352);
  static const Color secondaryLight = Color(0xFFE6FBF0);

  // Match Indicator Tiers
  static const Color matchHigh = Color(0xFF00D26A); // >= 70%
  static const Color matchMedium = Color(0xFFF59E0B); // 40% - 69%
  static const Color matchLow = Color(0xFFEF4444); // < 40%

  // Semantic & Feedback
  static const Color success = Color(0xFF00D26A);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
  static const Color info = Color(0xFF3B82F6);

  // Background & Surfaces
  static const Color background = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFF1F5F9);

  // Text Colors
  static const Color textPrimary = Color(0xFF1E293B);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color textMuted = Color(0xFF94A3B8);
  static const Color textInverse = Color(0xFFFFFFFF);

  // Borders & Dividers
  static const Color border = Color(0xFFE2E8F0);
  static const Color borderFocused = Color(0xFF0072FF);
  static const Color divider = Color(0xFFF1F5F9);

  // Brand Linear Gradient (Splash & Featured Cards)
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF0072FF),
      Color(0xFF00D26A),
    ],
  );
}
