import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/app_theme_colors.dart';

/// Circular AI match score gauge displaying percentage with color coding.
class MatchGauge extends StatelessWidget {
  final int score; // 0 - 100
  final double size;
  final double strokeWidth;
  final bool showLabel;

  const MatchGauge({
    super.key,
    required this.score,
    this.size = 64.0,
    this.strokeWidth = 6.0,
    this.showLabel = true,
  });

  Color get _gaugeColor {
    if (score >= 70) return AppColors.matchHigh;
    if (score >= 40) return AppColors.matchMedium;
    return AppColors.matchLow;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final clampedScore = score.clamp(0, 100);
    final progress = clampedScore / 100.0;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CircularProgressIndicator(
            value: progress,
            strokeWidth: strokeWidth,
            backgroundColor: p.border,
            valueColor: AlwaysStoppedAnimation<Color>(_gaugeColor),
          ),
          if (showLabel)
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$clampedScore%',
                  style: AppTextStyles.caption.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: size * 0.24,
                    color: _gaugeColor,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
