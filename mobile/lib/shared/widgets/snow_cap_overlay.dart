import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../features/profile/providers/preferences_provider.dart';
import '../models/season_atmosphere_mode.dart';
import 'season_atmosphere_overlay.dart';

/// Wraps a UI surface (Search bar, Category chip, Job card, Profile tile,
/// Floating Nav Bar) with a subtle, realistic top-edge seasonal surface effect:
///   - [SeasonAtmosphereMode.snow]: delicate powdery snow dusting + frost glints
///   - [SeasonAtmosphereMode.rainy]: wet glass sheen + glistening clear water droplets
///   - [SeasonAtmosphereMode.dry]: warm Cambodia golden sunlight rim highlight
///   - [SeasonAtmosphereMode.off]: completely hidden
///
/// Smoothly fades/cross-fades when switching seasons, with zero layout shift
/// and zero touch interception ([IgnorePointer]).
class SnowCapOverlay extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final double thickness;
  final double horizontalInset;
  final int seed;
  final SeasonAtmosphereMode? overrideMode;
  final ValueNotifier<double>? elapsedOverride;

  const SnowCapOverlay({
    super.key,
    required this.child,
    this.borderRadius = 18.0,
    this.thickness = 5.2,
    this.horizontalInset = 8.0,
    this.seed = 1,
    this.overrideMode,
    this.elapsedOverride,
  });

  @override
  Widget build(BuildContext context) {
    SeasonAtmosphereMode activeMode = overrideMode ?? SeasonAtmosphereMode.off;
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    if (overrideMode == null) {
      try {
        final prefs = context.watch<PreferencesProvider>();
        activeMode = prefs.effectiveSeasonMode;
        isDark = prefs.isDarkMode;
      } catch (_) {
        // Safe fallback in isolated widget tests without PreferencesProvider.
      }
    }

    final isActive = activeMode != SeasonAtmosphereMode.off;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: -1.5,
          left: horizontalInset,
          right: horizontalInset,
          height: activeMode == SeasonAtmosphereMode.rainy
              ? thickness + 28.0
              : thickness + 7.5,
          child: IgnorePointer(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 380),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: isActive
                  ? RepaintBoundary(
                      key: ValueKey('${activeMode.key}_$isDark'),
                      child: SizedBox.expand(
                        child: CustomPaint(
                          painter: _SeasonalSurfaceEdgePainter(
                            mode: activeMode,
                            thickness: thickness,
                            seed: seed,
                            isDark: isDark,
                            elapsedSource: elapsedOverride ??
                                SeasonAtmosphereClock.elapsed,
                            repaint: activeMode == SeasonAtmosphereMode.rainy
                                ? (elapsedOverride ??
                                    SeasonAtmosphereClock.elapsed)
                                : null,
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(key: ValueKey('off')),
            ),
          ),
        ),
      ],
    );
  }
}

class _SeasonalSurfaceEdgePainter extends CustomPainter {
  final SeasonAtmosphereMode mode;
  final double thickness;
  final int seed;
  final bool isDark;
  final ValueNotifier<double> elapsedSource;

  const _SeasonalSurfaceEdgePainter({
    required this.mode,
    required this.thickness,
    required this.seed,
    required this.isDark,
    required this.elapsedSource,
    super.repaint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 12) return;
    switch (mode) {
      case SeasonAtmosphereMode.snow:
        _paintSnowDusting(canvas, size);
        break;
      case SeasonAtmosphereMode.rainy:
        _paintRainWaterBeads(canvas, size);
        break;
      case SeasonAtmosphereMode.dry:
        _paintDrySunlitRim(canvas, size);
        break;
      case SeasonAtmosphereMode.auto:
      case SeasonAtmosphereMode.off:
        break;
    }
  }

  // ── SNOW: Delicate powdery snow dusting resting on top edge ──

  void _paintSnowDusting(Canvas canvas, Size size) {
    final w = size.width;
    const baseY = 2.0;
    final phase1 = seed * 1.37;
    final phase2 = seed * 2.91;

    const steps = 28;
    final topPts = <Offset>[];
    final botPts = <Offset>[];

    for (int i = 0; i <= steps; i++) {
      final u = i / steps;
      final x = u * w;
      final edgeTaper = math.sin(u * math.pi).clamp(0.0, 1.0);
      final smoothTaper = math.pow(edgeTaper, 0.55).toDouble();

      final waveTop = 0.55 +
          0.30 * math.sin(u * math.pi * 3.0 + phase1) +
          0.15 * math.cos(u * math.pi * 6.0 + phase2);
      final waveBot = 0.55 +
          0.28 * math.sin(u * math.pi * 4.5 + phase2) +
          0.17 * math.cos(u * math.pi * 8.0 + phase1);

      final topLift = (thickness * (isDark ? 0.36 : 0.52)) * waveTop * smoothTaper;
      final botDrop = (thickness * (isDark ? 0.72 : 0.85)) * waveBot * smoothTaper;

      topPts.add(Offset(x, baseY - topLift));
      botPts.add(Offset(x, baseY + botDrop));
    }

    final snowPath = Path()..moveTo(topPts.first.dx, baseY);
    for (int i = 1; i < topPts.length; i++) {
      final prev = topPts[i - 1];
      final curr = topPts[i];
      snowPath.quadraticBezierTo(
        prev.dx,
        prev.dy,
        (prev.dx + curr.dx) * 0.5,
        (prev.dy + curr.dy) * 0.5,
      );
    }
    snowPath.lineTo(w, baseY);
    for (int i = botPts.length - 1; i >= 1; i--) {
      final curr = botPts[i];
      final prev = botPts[i - 1];
      snowPath.quadraticBezierTo(
        curr.dx,
        curr.dy,
        (curr.dx + prev.dx) * 0.5,
        (curr.dy + prev.dy) * 0.5,
      );
    }
    snowPath.close();

    // Soft natural contact shadow underneath pure white snow so fluffy white
    // snow stands out realistically on white cards (never looks like blue water)
    canvas.save();
    canvas.translate(0, isDark ? 1.3 : 1.6);
    canvas.drawPath(
      snowPath,
      Paint()
        ..color = (isDark ? Colors.black : const Color(0xFF475569))
            .withValues(alpha: isDark ? 0.28 : 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4),
    );
    canvas.restore();

    // Soft powdery outer snow bloom
    canvas.drawPath(
      snowPath,
      Paint()
        ..color = Colors.white.withValues(alpha: isDark ? 0.32 : 0.75)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
    );

    // Pure fluffy white snow vertical gradient
    final gradRect = Rect.fromLTWH(0, 0, w, thickness + 4.0);
    canvas.drawPath(
      snowPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? [
                  const Color(0xFFFFFFFF).withValues(alpha: 0.92),
                  const Color(0xFFE2F1FF).withValues(alpha: 0.82),
                  const Color(0xFFC5DFF8).withValues(alpha: 0.64),
                ]
              : [
                  const Color(0xFFFFFFFF),
                  const Color(0xFFF8FAFC),
                  const Color(0xFFE2E8F0).withValues(alpha: 0.92),
                ],
          stops: const [0.0, 0.58, 1.0],
        ).createShader(gradRect),
    );

    // Tiny frost crystal glints
    final glintPaint = Paint()..color = Colors.white.withValues(alpha: 0.92);
    final glintCount = w > 180 ? 5 : 2;
    for (int g = 0; g < glintCount; g++) {
      final frac = 0.18 + (g / math.max(1, glintCount - 1)) * 0.64;
      final idx = (frac * steps).round().clamp(1, steps - 1);
      final pt = topPts[idx];
      canvas.drawCircle(Offset(pt.dx, pt.dy + 1.0), 0.75, glintPaint);
    }
  }

  // ── RAINY: Wet-glass sheen + animated swelling & dripping water droplets ──

  void _paintRainWaterBeads(Canvas canvas, Size size) {
    final w = size.width;
    const edgeY = 2.1;
    final t = elapsedSource.value;

    // 1. Delicate wet-glass specular sheen along the top edge
    final sheenRect = Rect.fromLTWH(0, edgeY - 0.8, w, 2.2);
    canvas.drawRect(
      sheenRect,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            (isDark ? const Color(0xFFBAE6FD) : const Color(0xFF38BDF8))
                .withValues(alpha: isDark ? 0.34 : 0.28),
            (isDark ? const Color(0xFFE0F2FE) : const Color(0xFF7DD3FC))
                .withValues(alpha: isDark ? 0.44 : 0.34),
            Colors.transparent,
          ],
          stops: const [0.0, 0.25, 0.75, 1.0],
        ).createShader(sheenRect),
    );

    // 2. Realistic beaded water droplets that collect, swell, and drip downward
    final rng = math.Random(seed * 73 + 19);
    final dropCount = w > 220 ? 7 : (w > 110 ? 4 : 2);
    final shadowPaint = Paint()
      ..color = (isDark ? Colors.black : const Color(0xFF1E3A8A))
          .withValues(alpha: isDark ? 0.34 : 0.16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4);
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.65;
    final trailPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.1;
    final glintPaint = Paint();

    for (int i = 0; i < dropCount; i++) {
      final baseFrac = (i + 0.5) / dropCount;
      final jitter = (rng.nextDouble() - 0.5) * (0.55 / dropCount);
      final u = (baseFrac + jitter).clamp(0.10, 0.90);
      final cx = u * w;
      final baseRx = 1.8 + rng.nextDouble() * 1.6;
      final baseRy = 1.3 + rng.nextDouble() * 1.2;
      final cycleLen = 3.6 + rng.nextDouble() * 4.4;
      final phaseOffset = rng.nextDouble() * cycleLen;
      final local = ((t + phaseOffset) % cycleLen) / cycleLen; // 0..1

      // Phase A (0.00..0.62): bead collects & swells gently on the rim
      // Phase B (0.62..0.94): droplet detaches, accelerates & glides downward
      // Phase C (0.94..1.00): fades cleanly as new bead starts forming
      double dropOffsetY = 0.0;
      double scaleX = 1.0;
      double scaleY = 1.0;
      double alphaMul = 1.0;

      if (local < 0.62) {
        final grow = (local / 0.62).clamp(0.0, 1.0);
        scaleX = 0.72 + 0.36 * grow;
        scaleY = 0.70 + 0.42 * grow;
        dropOffsetY = grow * 1.0;
      } else if (local < 0.94) {
        final fall = ((local - 0.62) / 0.32).clamp(0.0, 1.0);
        final easedFall = fall * fall; // gravity acceleration
        dropOffsetY = 1.0 + easedFall * 22.0;
        // Teardrop stretch while falling
        scaleX = 0.96 - 0.24 * fall;
        scaleY = 1.15 + 0.55 * fall;
        alphaMul = fall > 0.65 ? ((1.0 - fall) / 0.35).clamp(0.0, 1.0) : 1.0;
      } else {
        final reset = ((local - 0.94) / 0.06).clamp(0.0, 1.0);
        scaleX = 0.4 + 0.32 * reset;
        scaleY = 0.4 + 0.30 * reset;
        alphaMul = reset * 0.85;
      }

      if (alphaMul <= 0.02) continue;

      final rx = baseRx * scaleX;
      final ry = baseRy * scaleY;
      final cy = edgeY + ry * 0.45 + dropOffsetY;

      // Subtle glossy wet trail behind a sliding droplet
      if (dropOffsetY > 2.5) {
        trailPaint.color = (isDark
                ? const Color(0xFFBAE6FD)
                : const Color(0xFF38BDF8))
            .withValues(alpha: (isDark ? 0.24 : 0.20) * alphaMul);
        canvas.drawLine(
          Offset(cx, edgeY + 1.0),
          Offset(cx, cy - ry * 0.6),
          trailPaint,
        );
      }

      final dropRect = Rect.fromCenter(
        center: Offset(cx, cy),
        width: rx * 2,
        height: ry * 2,
      );

      // Soft refractive shadow under droplet
      canvas.drawOval(dropRect.shift(const Offset(0, 0.9)), shadowPaint);

      // Clear translucent water dome gradient
      final fillPaint = Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 1.0,
          colors: isDark
              ? [
                  const Color(0xFFFFFFFF).withValues(alpha: 0.56 * alphaMul),
                  const Color(0xFF7DD3FC).withValues(alpha: 0.30 * alphaMul),
                  const Color(0xFF0284C7).withValues(alpha: 0.14 * alphaMul),
                ]
              : [
                  const Color(0xFFFFFFFF).withValues(alpha: 0.88 * alphaMul),
                  const Color(0xFF7DD3FC).withValues(alpha: 0.62 * alphaMul),
                  const Color(0xFF0284C7).withValues(alpha: 0.36 * alphaMul),
                ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(dropRect);
      canvas.drawOval(dropRect, fillPaint);

      rimPaint.color = (isDark ? const Color(0xFFBAE6FD) : const Color(0xFF0369A1))
          .withValues(alpha: (isDark ? 0.46 : 0.48) * alphaMul);
      canvas.drawOval(dropRect, rimPaint);

      // Crisp specular white highlight dot
      glintPaint.color =
          Colors.white.withValues(alpha: (isDark ? 0.88 : 0.95) * alphaMul);
      canvas.drawCircle(
        Offset(cx - rx * 0.30, cy - ry * 0.26),
        (rx * 0.26).clamp(0.50, 1.0),
        glintPaint,
      );
    }
  }

  // ── DRY SEASON: Warm Cambodia golden sunlight rim catching top-right bevel ──

  void _paintDrySunlitRim(Canvas canvas, Size size) {
    final w = size.width;
    const edgeY = 2.0;

    // 1. Soft warm golden sun glow halo kissing the top edge (brightest top-right)
    final glowRect = Rect.fromLTWH(0, edgeY - 1.5, w, 5.5);
    canvas.drawRect(
      glowRect,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            const Color(0xFFFB923C).withValues(alpha: isDark ? 0.16 : 0.14),
            const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.28 : 0.24),
            const Color(0xFFFDE68A).withValues(alpha: isDark ? 0.48 : 0.42),
            Colors.transparent,
          ],
          stops: const [0.0, 0.18, 0.44, 0.74, 1.0],
        ).createShader(glowRect)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
    );

    // 2. Crisp sunlit bevel line along the upper rim (stronger toward top-right sun)
    final rimRect = Rect.fromLTWH(w * 0.06, edgeY - 0.4, w * 0.88, 1.6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rimRect, const Radius.circular(999)),
      Paint()
        ..shader = LinearGradient(
          colors: isDark
              ? [
                  Colors.transparent,
                  const Color(0xFFF59E0B).withValues(alpha: 0.26),
                  const Color(0xFFFBBF24).withValues(alpha: 0.46),
                  const Color(0xFFFFFBEB).withValues(alpha: 0.78),
                  Colors.transparent,
                ]
              : [
                  Colors.transparent,
                  const Color(0xFFFBBF24).withValues(alpha: 0.24),
                  const Color(0xFFEA580C).withValues(alpha: 0.42),
                  const Color(0xFFF59E0B).withValues(alpha: 0.72),
                  Colors.transparent,
                ],
          stops: const [0.0, 0.16, 0.42, 0.72, 1.0],
        ).createShader(rimRect),
    );
  }

  @override
  bool shouldRepaint(covariant _SeasonalSurfaceEdgePainter oldDelegate) {
    return oldDelegate.mode != mode ||
        oldDelegate.thickness != thickness ||
        oldDelegate.seed != seed ||
        oldDelegate.isDark != isDark;
  }
}
