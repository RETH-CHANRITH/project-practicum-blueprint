import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Discrete password strength tiers displayed on registration.
enum PasswordStrengthLevel {
  empty,
  weak,
  fair,
  good,
  strong,
}

/// Evaluates candidate password strength across 4 security criteria while
/// respecting the backend minimum 8-character constraint.
class PasswordStrength {
  final PasswordStrengthLevel level;
  final int activeSegments;
  final String label;
  final Color color;
  final bool hasMinLength;
  final bool hasMixedCase;
  final bool hasDigit;
  final bool hasSymbol;

  const PasswordStrength({
    required this.level,
    required this.activeSegments,
    required this.label,
    required this.color,
    required this.hasMinLength,
    required this.hasMixedCase,
    required this.hasDigit,
    required this.hasSymbol,
  });

  static PasswordStrength evaluate(String password) {
    if (password.isEmpty) {
      return const PasswordStrength(
        level: PasswordStrengthLevel.empty,
        activeSegments: 0,
        label: '',
        color: AppColors.border,
        hasMinLength: false,
        hasMixedCase: false,
        hasDigit: false,
        hasSymbol: false,
      );
    }

    final hasMinLength = password.length >= 8;
    final hasMixedCase =
        RegExp(r'[A-Z]').hasMatch(password) && RegExp(r'[a-z]').hasMatch(password);
    final hasDigit = RegExp(r'[0-9]').hasMatch(password);
    final hasSymbol = RegExp(r'[^a-zA-Z0-9\s]').hasMatch(password);

    int score = 0;
    if (hasMinLength) score++;
    if (hasMixedCase) score++;
    if (hasDigit) score++;
    if (hasSymbol) score++;

    // Never show Good/Strong if the backend 8-char minimum is not yet met.
    if (!hasMinLength && score > 1) {
      score = 1;
    }

    switch (score) {
      case 0:
      case 1:
        return PasswordStrength(
          level: PasswordStrengthLevel.weak,
          activeSegments: 1,
          label: 'Weak',
          color: AppColors.error,
          hasMinLength: hasMinLength,
          hasMixedCase: hasMixedCase,
          hasDigit: hasDigit,
          hasSymbol: hasSymbol,
        );
      case 2:
        return PasswordStrength(
          level: PasswordStrengthLevel.fair,
          activeSegments: 2,
          label: 'Fair',
          color: AppColors.warning,
          hasMinLength: hasMinLength,
          hasMixedCase: hasMixedCase,
          hasDigit: hasDigit,
          hasSymbol: hasSymbol,
        );
      case 3:
        return PasswordStrength(
          level: PasswordStrengthLevel.good,
          activeSegments: 3,
          label: 'Good',
          color: AppColors.primary,
          hasMinLength: hasMinLength,
          hasMixedCase: hasMixedCase,
          hasDigit: hasDigit,
          hasSymbol: hasSymbol,
        );
      default:
        return PasswordStrength(
          level: PasswordStrengthLevel.strong,
          activeSegments: 4,
          label: 'Strong',
          color: AppColors.secondary,
          hasMinLength: hasMinLength,
          hasMixedCase: hasMixedCase,
          hasDigit: hasDigit,
          hasSymbol: hasSymbol,
        );
    }
  }
}
