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
    final isSnow = activeMode == SeasonAtmosphereMode.snow;
    final isRainy = activeMode == SeasonAtmosphereMode.rainy;
    final clock = elapsedOverride ?? SeasonAtmosphereClock.elapsed;

    // For Snow, the crest sits strictly along the outer top rim & hugs the
    // exact top-left / top-right rounded corners (`left: 0, right: 0`), so it
    // never floats detached or spills inside over card text.
    // For Rainy & Dry, keep the original inset positioning intact.
    final overlayTop = isSnow ? -6.5 : -1.5;
    final overlayInset = isSnow ? 0.0 : horizontalInset;
    final overlayHeight = isSnow
        ? math.min(borderRadius, 36.0) + 8.5
        : (isRainy ? thickness + 28.0 : thickness + 7.5);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: overlayTop,
          left: overlayInset,
          right: overlayInset,
          height: overlayHeight,
          child: IgnorePointer(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 420),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: isActive
                  ? isSnow
                      ? TweenAnimationBuilder<double>(
                          key: ValueKey('snow_$isDark'),
                          tween: Tween<double>(begin: 0.0, end: 1.0),
                          duration: const Duration(milliseconds: 560),
                          curve: Curves.easeOutCubic,
                          builder: (context, growth, _) {
                            return RepaintBoundary(
                              child: SizedBox.expand(
                                child: CustomPaint(
                                  painter: _SeasonalSurfaceEdgePainter(
                                    mode: activeMode,
                                    borderRadius: borderRadius,
                                    thickness: thickness,
                                    seed: seed,
                                    isDark: isDark,
                                    growth: growth,
                                    elapsedSource: clock,
                                    repaint: null,
                                  ),
                                ),
                              ),
                            );
                          },
                        )
                      : RepaintBoundary(
                          key: ValueKey('${activeMode.key}_$isDark'),
                          child: SizedBox.expand(
                            child: CustomPaint(
                              painter: _SeasonalSurfaceEdgePainter(
                                mode: activeMode,
                                borderRadius: borderRadius,
                                thickness: thickness,
                                seed: seed,
                                isDark: isDark,
                                growth: 1.0,
                                elapsedSource: clock,
                                repaint: isRainy ? clock : null,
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
  final double borderRadius;
  final double thickness;
  final int seed;
  final bool isDark;
  final double growth;
  final ValueNotifier<double> elapsedSource;

  const _SeasonalSurfaceEdgePainter({
    required this.mode,
    required this.borderRadius,
    required this.thickness,
    required this.seed,
    required this.isDark,
    required this.growth,
    required this.elapsedSource,
    super.repaint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 12) return;
    switch (mode) {
      case SeasonAtmosphereMode.snow:
        _paintSnowCrest(canvas, size);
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

  // ── SNOW: Sleek minimalist pure-white snow crest resting on outer top rim ──

  static double _smoothstep(double edge0, double edge1, double x) {
    final t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
  }

  void _paintSnowCrest(Canvas canvas, Size size) {
    if (growth <= 0.01) return;

    final w = size.width;
    const cardTopY = 6.5; // matches Positioned(top: -6.5)
    final r = math.min(borderRadius, math.min(w * 0.48, 36.0)).clamp(4.0, 36.0);
    final isCircleLike = r >= w * 0.42;

    // Angular span along the rounded top shoulders:
    // Normal cards wrap cleanly around the top-left & top-right curves (~198°..342°).
    // Circular buttons (e.g. Profile dock button) rest cleanly across the crown (~216°..324°).
    final leftStartAngle = isCircleLike ? math.pi * 1.20 : math.pi * 1.10;
    final rightEndAngle = isCircleLike ? math.pi * 1.80 : math.pi * 1.90;

    final leftCenter = Offset(r, cardTopY + r);
    final rightCenter = Offset(w - r, cardTopY + r);
    final flatLen = math.max(0.0, w - 2.0 * r);
    final arcLen = (1.5 * math.pi - leftStartAngle) * r;
    final totalLen = arcLen * 2.0 + flatLen;
    if (totalLen <= 4.0) return;

    // Sample rim points + outward normals along: left arc -> flat top -> right arc
    final rimPts = <Offset>[];
    final topPts = <Offset>[];

    final maxCrest =
        (thickness * (isDark ? 0.78 : 0.94)).clamp(2.8, 4.8) * growth;
    final phase1 = (seed % 97) * 0.71;
    final phase2 = (seed % 53) * 1.19;

    const arcSteps = 10;
    final flatSteps = flatLen > 120 ? 22 : (flatLen > 40 ? 14 : 6);

    void addSample(Offset rimPt, Offset normal, double arcProgress) {
      // Sleek tapered shoulders so snow feathers crisply into the corner curves
      final leftTaper = _smoothstep(0.0, 0.14, arcProgress);
      final rightTaper = _smoothstep(0.0, 0.14, 1.0 - arcProgress);
      final taper = math.min(leftTaper, rightTaper);

      // Gentle, natural Claude-style wind-drifted ridge (calm & smooth, never bumpy)
      final drift = 0.76 +
          0.16 * math.sin(arcProgress * math.pi * 1.85 + phase1) +
          0.08 * math.cos(arcProgress * math.pi * 3.4 + phase2);
      final h = maxCrest * drift * taper;

      // Bottom edge seats cleanly onto the card's outer border along the inward
      // normal, tapering smoothly to 0 at both shoulder tips for a razor-clean feather.
      final seat = 0.65 * taper;
      rimPts.add(Offset(
        rimPt.dx - normal.dx * seat,
        rimPt.dy - normal.dy * seat,
      ));
      // Top snow surface rises cleanly outward with gravity-natural upward bias
      topPts.add(Offset(
        rimPt.dx + normal.dx * h * 0.34,
        rimPt.dy + normal.dy * h,
      ));
    }

    // 1. Top-left rounded shoulder arc
    for (int i = 0; i <= arcSteps; i++) {
      final frac = i / arcSteps;
      final angle = leftStartAngle + frac * (1.5 * math.pi - leftStartAngle);
      final cosA = math.cos(angle);
      final sinA = math.sin(angle);
      final pt = Offset(leftCenter.dx + cosA * r, leftCenter.dy + sinA * r);
      final u = (frac * arcLen) / totalLen;
      addSample(pt, Offset(cosA, sinA), u);
    }

    // 2. Flat top border span
    if (flatLen > 0.5) {
      for (int i = 1; i < flatSteps; i++) {
        final frac = i / flatSteps;
        final x = r + frac * flatLen;
        final u = (arcLen + frac * flatLen) / totalLen;
        addSample(Offset(x, cardTopY), const Offset(0.0, -1.0), u);
      }
    }

    // 3. Top-right rounded shoulder arc
    for (int i = 0; i <= arcSteps; i++) {
      final frac = i / arcSteps;
      final angle = 1.5 * math.pi + frac * (rightEndAngle - 1.5 * math.pi);
      final cosA = math.cos(angle);
      final sinA = math.sin(angle);
      final pt = Offset(rightCenter.dx + cosA * r, rightCenter.dy + sinA * r);
      final u = (arcLen + flatLen + frac * arcLen) / totalLen;
      addSample(pt, Offset(cosA, sinA), u);
    }

    if (topPts.length < 3) return;

    // Build smooth closed crest path (top snow contour -> bottom card rim)
    final crestPath = Path()..moveTo(topPts.first.dx, topPts.first.dy);
    for (int i = 1; i < topPts.length; i++) {
      final prev = topPts[i - 1];
      final curr = topPts[i];
      crestPath.quadraticBezierTo(
        prev.dx,
        prev.dy,
        (prev.dx + curr.dx) * 0.5,
        (prev.dy + curr.dy) * 0.5,
      );
    }
    crestPath.lineTo(topPts.last.dx, topPts.last.dy);
    crestPath.lineTo(rimPts.last.dx, rimPts.last.dy);
    for (int i = rimPts.length - 1; i >= 1; i--) {
      final curr = rimPts[i];
      final prev = rimPts[i - 1];
      crestPath.quadraticBezierTo(
        curr.dx,
        curr.dy,
        (curr.dx + prev.dx) * 0.5,
        (curr.dy + prev.dy) * 0.5,
      );
    }
    crestPath.close();

    // Build top-only contour path for crisp light-mode definition & shimmer
    final topEdgePath = Path()..moveTo(topPts.first.dx, topPts.first.dy);
    for (int i = 1; i < topPts.length; i++) {
      final prev = topPts[i - 1];
      final curr = topPts[i];
      topEdgePath.quadraticBezierTo(
        prev.dx,
        prev.dy,
        (prev.dx + curr.dx) * 0.5,
        (prev.dy + curr.dy) * 0.5,
      );
    }
    topEdgePath.lineTo(topPts.last.dx, topPts.last.dy);

    final alpha = growth.clamp(0.0, 1.0);

    if (isDark) {
      // Dark Mode: subtle frosty moonlight bloom behind the pure-white snow crest
      canvas.drawPath(
        crestPath,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.20 * alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0),
      );
    } else {
      // Light Mode: crisp soft daylight contact shadow resting on the top border
      // so pure-white snow pops clearly off white cards (never muddy or neon blue)
      canvas.save();
      canvas.translate(0, 1.35);
      canvas.drawPath(
        crestPath,
        Paint()
          ..color = const Color(0xFF334155).withValues(alpha: 0.24 * alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4),
      );
      canvas.restore();
    }

    // Crisp sculpted snow body fill (pure bright white crown + cool daylight base)
    final gradRect = Rect.fromLTWH(0, cardTopY - maxCrest - 1.0, w, maxCrest + 4.5);
    canvas.drawPath(
      crestPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? [
                  const Color(0xFFFFFFFF).withValues(alpha: 0.99 * alpha),
                  const Color(0xFFF6F8FB).withValues(alpha: 0.96 * alpha),
                  const Color(0xFFE7ECF2).withValues(alpha: 0.90 * alpha),
                ]
              : [
                  const Color(0xFFFFFFFF).withValues(alpha: 1.0 * alpha),
                  const Color(0xFFF3F8FE).withValues(alpha: 0.99 * alpha),
                  const Color(0xFFDCE9F7).withValues(alpha: 0.96 * alpha),
                ],
          stops: const [0.0, 0.56, 1.0],
        ).createShader(gradRect),
    );

    if (!isDark) {
      // Light mode soft icy-slate upper contour so the sculpted pure-white snow
      // cap looks natural and fluffy (never a hard double gray border)
      canvas.drawPath(
        topEdgePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.65
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF94A3B8).withValues(alpha: 0.30 * alpha),
      );
    } else {
      // Subtle crisp moonlight top highlight on dark cards
      canvas.drawPath(
        topEdgePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.85
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.85 * alpha),
      );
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
    // Lightweight translucent shadow (no real-time MaskFilter.blur per card)
    // so Rainy mode stays cool and 120fps smooth across long job feeds.
    final shadowPaint = Paint()
      ..color = (isDark ? Colors.black : const Color(0xFF1E3A8A))
          .withValues(alpha: isDark ? 0.24 : 0.12);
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
        oldDelegate.borderRadius != borderRadius ||
        oldDelegate.thickness != thickness ||
        oldDelegate.seed != seed ||
        oldDelegate.isDark != isDark ||
        oldDelegate.growth != growth;
  }
}
