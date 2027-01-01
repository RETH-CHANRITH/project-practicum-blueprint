import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Authentic 2-layer translucent liquid water wave ("ទឹករលក") painter for the
/// onboarding bottom tray: bold `low -> high -> low -> high` troughs and tall
/// crests matching the original dome height, with a crossing translucent back
/// wave and delicate surface sheen so it unmistakably reads as flowing water.
class OnboardingWaterWavePainter extends CustomPainter {
  final Animation<double> animation;
  final PageController? pageController;
  final double fallbackPage;

  OnboardingWaterWavePainter({
    required this.animation,
    this.pageController,
    this.fallbackPage = 0.0,
  }) : super(
          repaint: pageController != null
              ? Listenable.merge([animation, pageController])
              : animation,
        );

  double _readPageOffset() {
    final ctrl = pageController;
    if (ctrl != null && ctrl.hasClients && ctrl.position.haveDimensions) {
      return ctrl.page ?? fallbackPage;
    }
    return fallbackPage;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final pageOffset = _readPageOffset();
    final frac = (pageOffset - pageOffset.floor()).clamp(0.0, 1.0);
    final transitionSurge = math.sin(frac * math.pi);

    final idlePhase = animation.value * 2 * math.pi;
    final swipePhase = pageOffset * 1.5 * math.pi;

    // Back translucent wave (offset & counter-drifting for real liquid depth,
    // rising cleanly where the front wave dips -> unmistakable water motion).
    _drawWaterLayer(
      canvas: canvas,
      width: w,
      height: h,
      midY: 29.0,
      amplitude: 19.0 + (transitionSurge * 3.0),
      cycles: 1.75,
      phase: -idlePhase + swipePhase * 0.75 + 1.9,
      topColor: const Color(0x667CC4F8),
      bottomColor: const Color(0x38B9DCFA),
    );

    // Front primary liquid wave (tall low -> high -> low -> high crests,
    // valleys stay cleanly above the stationary CTA button at top = 66).
    final frontCrest = _buildWaveCrest(
      width: w,
      midY: 34.0,
      amplitude: 20.5 + (transitionSurge * 3.5),
      cycles: 2.0,
      phase: idlePhase + swipePhase,
    );
    final frontFill = Path.from(frontCrest)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    final frontPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xD9C8DFF7),
          Color(0xF5DDEAF9),
          Color(0xFFEAF2FC),
        ],
        stops: [0.0, 0.55, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(frontFill, frontPaint);

    // Soft translucent aqua-blue depth band just under the front crest.
    final sheenPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..color = Colors.white.withValues(alpha: 0.78);
    canvas.drawPath(frontCrest, sheenPaint);
  }

  void _drawWaterLayer({
    required Canvas canvas,
    required double width,
    required double height,
    required double midY,
    required double amplitude,
    required double cycles,
    required double phase,
    required Color topColor,
    required Color bottomColor,
  }) {
    final path = _buildWaveCrest(
      width: width,
      midY: midY,
      amplitude: amplitude,
      cycles: cycles,
      phase: phase,
    )
      ..lineTo(width, height)
      ..lineTo(0, height)
      ..close();

    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [topColor, bottomColor],
      ).createShader(Rect.fromLTWH(0, 0, width, height));
    canvas.drawPath(path, paint);
  }

  Path _buildWaveCrest({
    required double width,
    required double midY,
    required double amplitude,
    required double cycles,
    required double phase,
  }) {
    const int segments = 120;
    final path = Path();
    for (int i = 0; i <= segments; i++) {
      final ratio = i / segments;
      final x = ratio * width;
      final angle = ratio * cycles * 2 * math.pi - phase;
      // Slightly sharper crests + wider round troughs (Gerstner-style ocean wave!)
      final s = math.sin(angle);
      final gerstner = s + 0.14 * math.sin(2.0 * angle - 0.35);
      final y = (midY - gerstner * amplitude).clamp(4.0, 58.0);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path;
  }

  @override
  bool shouldRepaint(covariant OnboardingWaterWavePainter oldDelegate) =>
      oldDelegate.animation != animation ||
      oldDelegate.pageController != pageController ||
      oldDelegate.fallbackPage != fallbackPage;
}
