import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'cambodia_map_painter.dart';

/// Choreographs the smooth space-to-Earth-to-Cambodia hero sequence:
/// 1. Photorealistic Earth rotates calmly West -> East like a real planet in space.
/// 2. Concentric ripple waves pulse outward as the camera zooms into Cambodia.
/// 3. The real 25-province Cambodia map silhouette reveals with GPS pins & labels.
class EarthToCambodiaHero extends StatelessWidget {
  final Animation<double> progress;
  final Animation<double> pulseProgress;
  final double size;

  const EarthToCambodiaHero({
    super.key,
    required this.progress,
    required this.pulseProgress,
    this.size = 296,
  });

  double _interval(
    double t,
    double start,
    double end, [
    Curve curve = Curves.easeInOutCubic,
  ]) {
    if (t <= start) return 0.0;
    if (t >= end) return 1.0;
    return curve.transform(((t - start) / (end - start)).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final globeSize = size * 0.64;

    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: AnimatedBuilder(
          animation: Listenable.merge([progress, pulseProgress]),
          builder: (context, child) {
            final t = progress.value.clamp(0.0, 1.0);

            // Calm, real-life Earth entrance & spin (`0.00s -> 2.70s` of `4350ms`), then dive.
            final earthEnter = _interval(t, 0.00, 0.14, Curves.easeOutCubic);
            final earthExit = _interval(t, 0.50, 0.62, Curves.easeInCubic);
            final earthOpacity = (earthEnter * (1.0 - earthExit)).clamp(0.0, 1.0);

            final earthScaleIn =
                0.76 + 0.24 * _interval(t, 0.00, 0.42, Curves.easeOutCubic);
            final earthDive =
                1.0 + 1.35 * _interval(t, 0.48, 0.62, Curves.easeInCubic);
            final earthScale = earthScaleIn * earthDive;

            // Gentle real-life West->East globe drift (stays upright, never wheel-spins).
            final rotationEase = _interval(t, 0.00, 0.54, Curves.easeOutSine);
            final panDx = -globeSize * 0.05 * (1.0 - rotationEase);
            final axialTilt = -0.05 + 0.05 * rotationEase;

            return Stack(
              alignment: Alignment.center,
              children: [
                if (earthOpacity > 0.01)
                  Opacity(
                    opacity: earthOpacity,
                    child: Transform.scale(
                      scale: earthScale,
                      child: SizedBox(
                        width: globeSize,
                        height: globeSize,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF00B4D8)
                                    .withValues(alpha: 0.32),
                                blurRadius: 28,
                                spreadRadius: 4,
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child: Transform.translate(
                              offset: Offset(panDx, 0),
                              child: Transform.rotate(
                                angle: axialTilt,
                                child: Transform.scale(
                                  scale: 1.10,
                                  child: child,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                CustomPaint(
                  painter: _HeroOverlayPainter(
                    t: t,
                    pulseClock: pulseProgress.value.clamp(0.0, 1.0),
                  ),
                  size: Size.square(size),
                ),
              ],
            );
          },
          child: RepaintBoundary(
            child: Image.asset(
              'assets/images/splash_earth.png',
              fit: BoxFit.cover,
              cacheWidth: 640,
              gaplessPlayback: true,
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroOverlayPainter extends CustomPainter {
  final double t;
  final double pulseClock;

  _HeroOverlayPainter({
    required this.t,
    required this.pulseClock,
  });

  double _interval(
    double start,
    double end, [
    Curve curve = Curves.easeInOutCubic,
  ]) {
    if (t <= start) return 0.0;
    if (t >= end) return 1.0;
    return curve.transform(((t - start) / (end - start)).clamp(0.0, 1.0));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // 1. Southeast Asia lock pulse right before diving into Cambodia (0.38 -> 0.52).
    final lockP = _interval(0.38, 0.52, Curves.easeOutCubic);
    if (lockP > 0.01 && lockP < 0.99) {
      final lockAlpha = math.sin(lockP * math.pi).clamp(0.0, 1.0);
      final targetCenter = center.translate(-size.width * 0.01, size.height * 0.01);
      canvas.drawCircle(
        targetCenter,
        6.0 + 18.0 * lockP,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFF6EE7B7).withValues(alpha: 0.85 * lockAlpha),
      );
      canvas.drawCircle(
        targetCenter,
        3.5,
        Paint()..color = const Color(0xFF34F5A4).withValues(alpha: lockAlpha),
      );
    }

    // 2. Concentric halo ripple waves bridging Earth -> Cambodia cleanly.
    _drawRippleRings(canvas, center, size.width);

    // 3. Real 25-province Cambodia map, Tonlé Sap, islands, pins & city labels (0.51 -> 1.00).
    final mapFade = _interval(0.51, 0.64, Curves.easeOutCubic);
    final mapScale = 0.54 + 0.46 * _interval(0.51, 0.68, Curves.easeOutQuart);
    final provinceReveal = _interval(0.58, 0.78, Curves.easeOutCubic);
    final arcsProgress = _interval(0.62, 0.84, Curves.easeOutCubic);
    final pinsProgress = _interval(0.60, 0.95, Curves.linear);

    CambodiaMapRenderer.paint(
      canvas: canvas,
      size: size,
      mapOpacity: mapFade,
      mapScale: mapScale,
      provinceReveal: provinceReveal,
      arcsProgress: arcsProgress,
      pinsProgress: pinsProgress,
      pulseClock: pulseClock,
    );
  }

  void _drawRippleRings(Canvas canvas, Offset center, double width) {
    final ringSpecs = [
      (start: 0.38, end: 0.68, maxRadius: width * 0.49, color: const Color(0xFF7DD3FC)),
      (start: 0.45, end: 0.75, maxRadius: width * 0.46, color: const Color(0xFF5EEAD4)),
      (start: 0.52, end: 0.82, maxRadius: width * 0.48, color: const Color(0xFFA7F3D0)),
    ];

    for (final spec in ringSpecs) {
      final p = _interval(spec.start, spec.end, Curves.easeOutCubic);
      if (p <= 0.01 || p >= 0.99) continue;

      final radius = width * 0.14 + (spec.maxRadius - width * 0.14) * p;
      final alpha = ((1.0 - p) * 0.50).clamp(0.0, 1.0);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 * (1.0 - p * 0.45)
          ..color = spec.color.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HeroOverlayPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.pulseClock != pulseClock;
}
