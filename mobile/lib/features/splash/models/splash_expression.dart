import 'dart:ui';

/// Parametric eye state for one expression pose on the splash mascot loader.
class SplashExpression {
  final Offset gazeOffset;
  final double leftEyeWidth;
  final double leftEyeHeight;
  final double leftEyeAngle;
  final double rightEyeWidth;
  final double rightEyeHeight;
  final double rightEyeAngle;
  final double eyeSpacing;
  final double headTilt;

  const SplashExpression({
    required this.gazeOffset,
    required this.leftEyeWidth,
    required this.leftEyeHeight,
    this.leftEyeAngle = 0.0,
    required this.rightEyeWidth,
    required this.rightEyeHeight,
    this.rightEyeAngle = 0.0,
    this.eyeSpacing = 0.25,
    this.headTilt = 0.0,
  });

  /// Smoothly interpolates between two expression poses.
  static SplashExpression lerp(
    SplashExpression a,
    SplashExpression b,
    double t,
  ) {
    return SplashExpression(
      gazeOffset: Offset.lerp(a.gazeOffset, b.gazeOffset, t) ?? a.gazeOffset,
      leftEyeWidth: lerpDouble(a.leftEyeWidth, b.leftEyeWidth, t)!,
      leftEyeHeight: lerpDouble(a.leftEyeHeight, b.leftEyeHeight, t)!,
      leftEyeAngle: lerpDouble(a.leftEyeAngle, b.leftEyeAngle, t)!,
      rightEyeWidth: lerpDouble(a.rightEyeWidth, b.rightEyeWidth, t)!,
      rightEyeHeight: lerpDouble(a.rightEyeHeight, b.rightEyeHeight, t)!,
      rightEyeAngle: lerpDouble(a.rightEyeAngle, b.rightEyeAngle, t)!,
      eyeSpacing: lerpDouble(a.eyeSpacing, b.eyeSpacing, t)!,
      headTilt: lerpDouble(a.headTilt, b.headTilt, t)!,
    );
  }

  /// Complete sequence of 16 expressive poses matching the character expression chart.
  static const List<SplashExpression> sequence = [
    // 1. Neutral
    SplashExpression(
      gazeOffset: Offset(0.18, -0.18),
      leftEyeWidth: 0.11,
      leftEyeHeight: 0.21,
      leftEyeAngle: -0.10,
      rightEyeWidth: 0.10,
      rightEyeHeight: 0.19,
      rightEyeAngle: -0.10,
      eyeSpacing: 0.21,
      headTilt: 0.03,
    ),
    // 2. Attentive
    SplashExpression(
      gazeOffset: Offset(0.0, -0.05),
      leftEyeWidth: 0.11,
      leftEyeHeight: 0.24,
      rightEyeWidth: 0.11,
      rightEyeHeight: 0.24,
      eyeSpacing: 0.23,
    ),
    // 3. Surprised
    SplashExpression(
      gazeOffset: Offset(0.0, 0.02),
      leftEyeWidth: 0.19,
      leftEyeHeight: 0.22,
      rightEyeWidth: 0.19,
      rightEyeHeight: 0.22,
      eyeSpacing: 0.26,
    ),
    // 4. Excited
    SplashExpression(
      gazeOffset: Offset(0.02, 0.08),
      leftEyeWidth: 0.17,
      leftEyeHeight: 0.27,
      leftEyeAngle: -0.12,
      rightEyeWidth: 0.17,
      rightEyeHeight: 0.27,
      rightEyeAngle: 0.12,
      eyeSpacing: 0.25,
      headTilt: 0.04,
    ),
    // 5. Happy
    SplashExpression(
      gazeOffset: Offset(0.0, -0.14),
      leftEyeWidth: 0.16,
      leftEyeHeight: 0.09,
      rightEyeWidth: 0.16,
      rightEyeHeight: 0.09,
      eyeSpacing: 0.25,
    ),
    // 6. Laughing
    SplashExpression(
      gazeOffset: Offset(0.0, -0.14),
      leftEyeWidth: 0.16,
      leftEyeHeight: 0.08,
      leftEyeAngle: -0.22,
      rightEyeWidth: 0.16,
      rightEyeHeight: 0.08,
      rightEyeAngle: 0.22,
      eyeSpacing: 0.25,
      headTilt: -0.04,
    ),
    // 7. Angry
    SplashExpression(
      gazeOffset: Offset(0.0, -0.11),
      leftEyeWidth: 0.17,
      leftEyeHeight: 0.10,
      leftEyeAngle: 0.36,
      rightEyeWidth: 0.17,
      rightEyeHeight: 0.10,
      rightEyeAngle: -0.36,
      eyeSpacing: 0.25,
    ),
    // 8. Sad
    SplashExpression(
      gazeOffset: Offset(0.0, 0.08),
      leftEyeWidth: 0.15,
      leftEyeHeight: 0.11,
      leftEyeAngle: -0.38,
      rightEyeWidth: 0.15,
      rightEyeHeight: 0.11,
      rightEyeAngle: 0.38,
      eyeSpacing: 0.24,
      headTilt: -0.03,
    ),
    // 9. Scared
    SplashExpression(
      gazeOffset: Offset(0.0, 0.16),
      leftEyeWidth: 0.15,
      leftEyeHeight: 0.28,
      rightEyeWidth: 0.15,
      rightEyeHeight: 0.28,
      eyeSpacing: 0.25,
    ),
    // 10. Suspicious
    SplashExpression(
      gazeOffset: Offset(0.14, -0.04),
      leftEyeWidth: 0.11,
      leftEyeHeight: 0.21,
      rightEyeWidth: 0.14,
      rightEyeHeight: 0.08,
      eyeSpacing: 0.23,
      headTilt: 0.03,
    ),
    // 11. Confused
    SplashExpression(
      gazeOffset: Offset(-0.04, -0.03),
      leftEyeWidth: 0.15,
      leftEyeHeight: 0.09,
      leftEyeAngle: 0.26,
      rightEyeWidth: 0.11,
      rightEyeHeight: 0.17,
      eyeSpacing: 0.23,
      headTilt: -0.06,
    ),
    // 12. Curious
    SplashExpression(
      gazeOffset: Offset(0.16, 0.03),
      leftEyeWidth: 0.12,
      leftEyeHeight: 0.24,
      leftEyeAngle: -0.10,
      rightEyeWidth: 0.10,
      rightEyeHeight: 0.18,
      rightEyeAngle: -0.10,
      eyeSpacing: 0.22,
      headTilt: 0.07,
    ),
    // 13. Proud
    SplashExpression(
      gazeOffset: Offset(0.0, -0.13),
      leftEyeWidth: 0.15,
      leftEyeHeight: 0.09,
      leftEyeAngle: 0.16,
      rightEyeWidth: 0.15,
      rightEyeHeight: 0.09,
      rightEyeAngle: -0.16,
      eyeSpacing: 0.24,
    ),
    // 14. Shy
    SplashExpression(
      gazeOffset: Offset(-0.14, 0.13),
      leftEyeWidth: 0.11,
      leftEyeHeight: 0.17,
      leftEyeAngle: -0.12,
      rightEyeWidth: 0.11,
      rightEyeHeight: 0.17,
      rightEyeAngle: -0.12,
      eyeSpacing: 0.22,
      headTilt: -0.05,
    ),
    // 15. Unimpressed
    SplashExpression(
      gazeOffset: Offset(-0.14, -0.04),
      leftEyeWidth: 0.15,
      leftEyeHeight: 0.07,
      rightEyeWidth: 0.15,
      rightEyeHeight: 0.07,
      eyeSpacing: 0.23,
    ),
    // 16. Sleepy
    SplashExpression(
      gazeOffset: Offset(0.08, 0.09),
      leftEyeWidth: 0.11,
      leftEyeHeight: 0.08,
      rightEyeWidth: 0.11,
      rightEyeHeight: 0.08,
      eyeSpacing: 0.23,
    ),
  ];

  /// Samples the continuous expression loop at normalized progress `t in [0, 1]`.
  static SplashExpression sampleAt(double t) {
    final list = sequence;
    final scaled = (t.clamp(0.0, 1.0)) * (list.length - 1);
    final idx = scaled.floor().clamp(0, list.length - 2);
    final frac = (scaled - idx).clamp(0.0, 1.0);
    return lerp(list[idx], list[idx + 1], frac);
  }
}
