import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/splash_expression.dart';

/// Compact animated loading mascot colored in the Onboarding Next CTA jade-mint
/// gradient (#43C99F -> #35B78E), smoothly morphing through all 16 expressions.
class SplashExpressionLoader extends StatelessWidget {
  final Animation<double> progress;
  final Animation<double> pulseProgress;
  final double size;

  const SplashExpressionLoader({
    super.key,
    required this.progress,
    required this.pulseProgress,
    this.size = 40,
  });

  // Matches OnboardingBottomBar CTA pill gradient exactly.
  static const Color _mintTop = Color(0xFF43C99F);
  static const Color _mintBottom = Color(0xFF35B78E);

  @override
  Widget build(BuildContext context) {
    final entranceFade = CurvedAnimation(
      parent: progress,
      curve: const Interval(0.04, 0.18, curve: Curves.easeOutCubic),
    );

    return FadeTransition(
      opacity: entranceFade,
      child: RepaintBoundary(
        child: SizedBox(
          width: size,
          height: size,
          child: AnimatedBuilder(
            animation: Listenable.merge([progress, pulseProgress]),
            builder: (context, _) {
              final pose = SplashExpression.sampleAt(progress.value);
              final bob =
                  math.sin(pulseProgress.value * math.pi * 2) * 1.8;

              return Transform.translate(
                offset: Offset(0, bob),
                child: Transform.rotate(
                  angle: pose.headTilt,
                  child: CustomPaint(
                    painter: _ExpressionLoaderPainter(
                      pose: pose,
                      mintTop: _mintTop,
                      mintBottom: _mintBottom,
                    ),
                    size: Size.square(size),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ExpressionLoaderPainter extends CustomPainter {
  final SplashExpression pose;
  final Color mintTop;
  final Color mintBottom;

  _ExpressionLoaderPainter({
    required this.pose,
    required this.mintTop,
    required this.mintBottom,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final rect = Offset.zero & size;

    // Soft jade-mint ambient glow matching Onboarding CTA shadow.
    canvas.drawCircle(
      center,
      radius * 1.12,
      Paint()
        ..color = const Color(0xFF3EC198).withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );

    // Spherical orb colored with exact bottom Next button mint gradient.
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [mintTop, mintBottom],
        ).createShader(rect),
    );

    // Subtle crisp top highlight rim.
    canvas.drawCircle(
      center,
      radius - 0.6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.white.withValues(alpha: 0.24),
    );

    // Eyes anchored by expression gaze & spacing.
    final gazeCenter = Offset(
      center.dx + pose.gazeOffset.dx * radius,
      center.dy + pose.gazeOffset.dy * radius,
    );
    final halfGap = (pose.eyeSpacing * radius);

    _drawEye(
      canvas: canvas,
      center: gazeCenter.translate(-halfGap, 0),
      width: pose.leftEyeWidth * size.width,
      height: pose.leftEyeHeight * size.height,
      angle: pose.leftEyeAngle,
    );
    _drawEye(
      canvas: canvas,
      center: gazeCenter.translate(halfGap, 0),
      width: pose.rightEyeWidth * size.width,
      height: pose.rightEyeHeight * size.height,
      angle: pose.rightEyeAngle,
    );
  }

  void _drawEye({
    required Canvas canvas,
    required Offset center,
    required double width,
    required double height,
    required double angle,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final rrect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: width, height: height),
      Radius.circular(math.min(width, height) / 2),
    );
    canvas.drawRRect(
      rrect,
      Paint()..color = const Color(0xFFFAFFFD),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ExpressionLoaderPainter oldDelegate) =>
      oldDelegate.pose.gazeOffset != pose.gazeOffset ||
      oldDelegate.pose.leftEyeHeight != pose.leftEyeHeight ||
      oldDelegate.pose.rightEyeHeight != pose.rightEyeHeight ||
      oldDelegate.pose.leftEyeAngle != pose.leftEyeAngle ||
      oldDelegate.pose.rightEyeAngle != pose.rightEyeAngle;
}
