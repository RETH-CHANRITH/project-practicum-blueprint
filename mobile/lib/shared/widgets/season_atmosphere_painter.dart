import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/season_atmosphere_mode.dart';

class _RainDrop {
  final double x;
  final double yOffset;
  final double length;
  final double speed;
  final double thickness;
  final double alpha;

  const _RainDrop({
    required this.x,
    required this.yOffset,
    required this.length,
    required this.speed,
    required this.thickness,
    required this.alpha,
  });
}

class _DryMote {
  final double x;
  final double yOffset;
  final double radius;
  final double speed;
  final double driftAmp;
  final double phase;
  final double alpha;

  const _DryMote({
    required this.x,
    required this.yOffset,
    required this.radius,
    required this.speed,
    required this.driftAmp,
    required this.phase,
    required this.alpha,
  });
}

class _SnowFlake {
  final double x;
  final double yOffset;
  final double radius;
  final double speed;
  final double swayAmp;
  final double swayFreq;
  final double phase;
  final double rotationSpeed;
  final double alpha;
  final bool isCrystal;

  const _SnowFlake({
    required this.x,
    required this.yOffset,
    required this.radius,
    required this.speed,
    required this.swayAmp,
    required this.swayFreq,
    required this.phase,
    required this.rotationSpeed,
    required this.alpha,
    required this.isCrystal,
  });
}

/// Lightweight, allocation-free CustomPainter rendering subtle live-wallpaper
/// seasonal atmospheres across the app at 60/120fps:
///   - [SeasonAtmosphereMode.rainy]: light angled rain + occasional visual
///     lightning bolt & sky flash peak (no sound).
///   - [SeasonAtmosphereMode.dry]: warm Cambodia dry-season golden sun glow,
///     soft drifting sunbeams, and sunlit heat-shimmer motes.
///   - [SeasonAtmosphereMode.snow]: multi-depth soft drifting snowflakes.
class SeasonAtmospherePainter extends CustomPainter {
  final SeasonAtmosphereMode mode;
  final double elapsedSeconds;
  final double intensity;
  final bool isDark;

  static final List<_RainDrop> _rainDrops = _buildRainDrops();
  static final List<_DryMote> _dryMotes = _buildDryMotes();
  static final List<_SnowFlake> _snowFlakes = _buildSnowFlakes();

  const SeasonAtmospherePainter({
    required this.mode,
    required this.elapsedSeconds,
    required this.intensity,
    required this.isDark,
  });

  static List<_RainDrop> _buildRainDrops() {
    final rng = math.Random(202605);
    return List.generate(52, (_) {
      final depth = rng.nextDouble(); // 0 = distant mist drop, 1 = near rain streak
      return _RainDrop(
        x: rng.nextDouble(),
        yOffset: rng.nextDouble(),
        length: 13.0 + depth * 22.0,
        speed: 0.42 + depth * 0.36,
        thickness: 0.75 + depth * 0.75,
        alpha: 0.16 + depth * 0.28,
      );
    });
  }

  static List<_DryMote> _buildDryMotes() {
    final rng = math.Random(202611);
    return List.generate(32, (_) {
      final depth = rng.nextDouble();
      return _DryMote(
        x: rng.nextDouble(),
        yOffset: rng.nextDouble(),
        radius: 1.4 + depth * 3.2,
        speed: 0.020 + depth * 0.032,
        driftAmp: 12.0 + depth * 20.0,
        phase: rng.nextDouble() * math.pi * 2,
        alpha: 0.16 + depth * 0.24,
      );
    });
  }

  static List<_SnowFlake> _buildSnowFlakes() {
    final rng = math.Random(202612);
    return List.generate(68, (i) {
      final depth = rng.nextDouble(); // 0 = distant bokeh, 1 = near crystal
      final isCrystal = i % 2 == 0 && depth > 0.25;
      return _SnowFlake(
        x: rng.nextDouble(),
        yOffset: rng.nextDouble(),
        radius: isCrystal ? (3.0 + depth * 3.1) : (1.1 + depth * 2.0),
        speed: 0.032 + depth * 0.044,
        swayAmp: 10.0 + depth * 22.0,
        swayFreq: 0.45 + rng.nextDouble() * 0.65,
        phase: rng.nextDouble() * math.pi * 2,
        rotationSpeed:
            (rng.nextBool() ? 1 : -1) * (0.25 + rng.nextDouble() * 0.45),
        alpha: 0.26 + depth * 0.48,
        isCrystal: isCrystal,
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (intensity <= 0.005 || mode == SeasonAtmosphereMode.off) return;

    switch (mode) {
      case SeasonAtmosphereMode.rainy:
        _paintRainy(canvas, size);
        break;
      case SeasonAtmosphereMode.dry:
        _paintDry(canvas, size);
        break;
      case SeasonAtmosphereMode.snow:
        _paintSnow(canvas, size);
        break;
      case SeasonAtmosphereMode.auto:
      case SeasonAtmosphereMode.off:
        break;
    }
  }

  // ── RAINY SEASON (Light rain + occasional Thunder/Lightning Flash Peak) ──

  void _paintRainy(Canvas canvas, Size size) {
    final t = elapsedSeconds;

    // 1. Soft atmospheric overcast wash at the very top
    final mistRect = Rect.fromLTWH(0, 0, size.width, size.height * 0.30);
    final mistColor = isDark
        ? const Color(0xFF4F7CAC).withValues(alpha: 0.07 * intensity)
        : const Color(0xFF334155).withValues(alpha: 0.13 * intensity);
    canvas.drawRect(
      mistRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [mistColor, mistColor.withValues(alpha: 0.0)],
        ).createShader(mistRect),
    );

    // 2. Occasional Thunder & Lightning Flash Peak (pure visual, ~9.2s cycle)
    const cycle = 9.2;
    final cycleIndex = (t / cycle).floor();
    final localT = t - (cycleIndex * cycle);
    final flash = _lightningPeak(localT);
    if (flash > 0.01) {
      final anchorX = (cycleIndex.isEven ? 0.76 : 0.24) * size.width;
      final skyGlowRect = Rect.fromLTWH(0, 0, size.width, size.height * 0.62);
      final flashColor = isDark
          ? const Color(0xFFE0F2FE)
          : const Color(0xFF38BDF8);
      final flashAlpha = (isDark ? 0.28 : 0.26) * flash * intensity;

      canvas.drawRect(
        skyGlowRect,
        Paint()
          ..shader = RadialGradient(
            center: Alignment(cycleIndex.isEven ? 0.52 : -0.52, -0.95),
            radius: 1.25,
            colors: [
              flashColor.withValues(alpha: flashAlpha),
              flashColor.withValues(alpha: flashAlpha * 0.38),
              Colors.transparent,
            ],
            stops: const [0.0, 0.45, 1.0],
          ).createShader(skyGlowRect),
      );

      // Subtle forked lightning bolt in the upper sky during peak flash
      if (flash > 0.18) {
        _drawLightningBolt(
          canvas,
          originX: anchorX,
          height: size.height * 0.27,
          direction: cycleIndex.isEven ? -1.0 : 1.0,
          strength: flash * intensity,
        );
      }
    }

    // 3. Realistic multi-depth rain streaks with bright droplet tip highlight
    final baseColor = isDark
        ? const Color(0xFFBFDBFE)
        : const Color(0xFF0284C7);
    final tipColor = isDark
        ? const Color(0xFFF0F9FF)
        : const Color(0xFF0369A1);
    final dropPaint = Paint()..strokeCap = StrokeCap.round;
    final tipPaint = Paint()..style = PaintingStyle.fill;

    for (final d in _rainDrops) {
      final yNorm = (d.yOffset + t * d.speed) % 1.12 - 0.06;
      final xNorm = (d.x - t * d.speed * 0.14) % 1.0;
      final xPos = (xNorm < 0 ? xNorm + 1.0 : xNorm) * size.width;
      final yPos = yNorm * size.height;

      final bottomFade = yNorm > 0.88
          ? ((1.06 - yNorm) / 0.18).clamp(0.0, 1.0)
          : 1.0;
      final alpha = (d.alpha * (isDark ? 1.0 : 0.78) * intensity * bottomFade)
          .clamp(0.0, 0.65);
      if (alpha <= 0.01) continue;

      final endPt = Offset(xPos - d.length * 0.20, yPos + d.length);
      dropPaint
        ..color = baseColor.withValues(alpha: alpha)
        ..strokeWidth = d.thickness;
      canvas.drawLine(Offset(xPos, yPos), endPt, dropPaint);

      // Tiny glistening water head at the leading tip of foreground drops
      if (d.thickness > 1.05) {
        tipPaint.color = tipColor.withValues(alpha: (alpha * 1.25).clamp(0.0, 0.75));
        canvas.drawCircle(endPt, d.thickness * 0.85, tipPaint);
      }
    }
  }

  /// Double-flicker lightning envelope over ~0.68s inside each 10.5s cycle:
  /// sharp main peak -> brief dip -> secondary after-flash -> smooth decay.
  double _lightningPeak(double localT) {
    // Trigger between 2.2s and 2.88s in each cycle
    final dt = localT - 2.2;
    if (dt < 0.0 || dt > 0.68) return 0.0;
    if (dt < 0.07) return dt / 0.07; // sharp rise to 1.0
    if (dt < 0.18) return 1.0 - ((dt - 0.07) / 0.11) * 0.78; // dip to 0.22
    if (dt < 0.26) return 0.22 + ((dt - 0.18) / 0.08) * 0.66; // 2nd peak 0.88
    return 0.88 * (1.0 - ((dt - 0.26) / 0.42)).clamp(0.0, 1.0); // smooth fade
  }

  void _drawLightningBolt(
    Canvas canvas, {
    required double originX,
    required double height,
    required double direction,
    required double strength,
  }) {
    final path = Path()
      ..moveTo(originX, 0)
      ..lineTo(originX + direction * 12, height * 0.26)
      ..lineTo(originX - direction * 4, height * 0.34)
      ..lineTo(originX + direction * 18, height * 0.66)
      ..lineTo(originX + direction * 4, height * 0.72)
      ..lineTo(originX + direction * 22, height);

    final branch = Path()
      ..moveTo(originX + direction * 12, height * 0.26)
      ..lineTo(originX + direction * 30, height * 0.48);

    final glowColor = isDark
        ? const Color(0xFF93C5FD)
        : const Color(0xFF0284C7);
    final coreColor = isDark
        ? const Color(0xFFF8FAFC)
        : const Color(0xFF0369A1);

    final glowPaint = Paint()
      ..color = glowColor.withValues(alpha: (isDark ? 0.32 : 0.42) * strength)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0);

    final corePaint = Paint()
      ..color = coreColor.withValues(alpha: (isDark ? 0.52 : 0.62) * strength)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, glowPaint);
    canvas.drawPath(branch, glowPaint);
    canvas.drawPath(path, corePaint);
    canvas.drawPath(branch, corePaint);
  }

  // ── DRY SEASON (Blazing Starburst Sun Top-Right -> Shining Down-Left) ──

  void _paintDry(Canvas canvas, Size size) {
    final t = elapsedSeconds;
    final breath = 0.90 + 0.10 * math.sin(t * 0.95);
    final sunCenter = Offset(size.width * 0.92, size.height * 0.055);
    final minDim = math.min(size.width, size.height);

    const sunWhite = Color(0xFFFFFFFF);
    const sunCream = Color(0xFFFFFBEB);
    final sunYellow = isDark
        ? const Color(0xFFFDE047)
        : const Color(0xFFFACC15);
    final sunGold = isDark
        ? const Color(0xFFF59E0B)
        : const Color(0xFFF59E0B);
    final sunOrange = isDark
        ? const Color(0xFFEA580C)
        : const Color(0xFFEA580C);

    // 1. Wide warm golden-orange tropical sun wash from TOP-RIGHT -> DOWN-LEFT
    final sunAtmosphereRect = Rect.fromLTWH(0, 0, size.width, size.height * 0.85);
    canvas.drawRect(
      sunAtmosphereRect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.84, -0.88),
          radius: 1.48,
          colors: [
            sunCream.withValues(alpha: (isDark ? 0.34 : 0.38) * breath * intensity),
            sunYellow.withValues(alpha: (isDark ? 0.22 : 0.24) * breath * intensity),
            sunOrange.withValues(alpha: (isDark ? 0.11 : 0.12) * breath * intensity),
            Colors.transparent,
          ],
          stops: const [0.0, 0.18, 0.48, 1.0],
        ).createShader(sunAtmosphereRect),
    );

    // 2. Soft feathered starburst rays radiating from the sun core (slowly rotating)
    const rayCount = 14;
    final rayBlurPaint = Paint()
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7.5);
    for (int r = 0; r < rayCount; r++) {
      final angle = (r * (math.pi * 2.0) / rayCount) + t * 0.055;
      final isMajor = r.isEven;
      final pulse = 0.84 + 0.16 * math.sin(t * 1.1 + r * 1.35);
      final rayLen = minDim * (isMajor ? 0.56 : 0.38) * pulse;
      final halfAngle = isMajor ? 0.115 : 0.075;

      final tip = Offset(
        sunCenter.dx + math.cos(angle) * rayLen,
        sunCenter.dy + math.sin(angle) * rayLen,
      );
      final baseRadius = minDim * 0.045;
      final leftBase = Offset(
        sunCenter.dx + math.cos(angle - halfAngle) * baseRadius,
        sunCenter.dy + math.sin(angle - halfAngle) * baseRadius,
      );
      final rightBase = Offset(
        sunCenter.dx + math.cos(angle + halfAngle) * baseRadius,
        sunCenter.dy + math.sin(angle + halfAngle) * baseRadius,
      );
      final midLeft = Offset(
        sunCenter.dx + math.cos(angle - halfAngle * 0.55) * (rayLen * 0.42),
        sunCenter.dy + math.sin(angle - halfAngle * 0.55) * (rayLen * 0.42),
      );
      final midRight = Offset(
        sunCenter.dx + math.cos(angle + halfAngle * 0.55) * (rayLen * 0.42),
        sunCenter.dy + math.sin(angle + halfAngle * 0.55) * (rayLen * 0.42),
      );

      final starRay = Path()
        ..moveTo(sunCenter.dx, sunCenter.dy)
        ..lineTo(leftBase.dx, leftBase.dy)
        ..quadraticBezierTo(midLeft.dx, midLeft.dy, tip.dx, tip.dy)
        ..quadraticBezierTo(midRight.dx, midRight.dy, rightBase.dx, rightBase.dy)
        ..close();

      final rayAlpha = (isMajor
              ? (isDark ? 0.24 : 0.28)
              : (isDark ? 0.16 : 0.20)) *
          pulse *
          intensity;

      rayBlurPaint.shader = LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [
          sunWhite.withValues(alpha: rayAlpha),
          sunYellow.withValues(alpha: rayAlpha * 0.72),
          sunOrange.withValues(alpha: rayAlpha * 0.22),
          Colors.transparent,
        ],
        stops: const [0.0, 0.28, 0.65, 1.0],
      ).createShader(
        Rect.fromCircle(center: sunCenter, radius: rayLen),
      );
      canvas.drawPath(starRay, rayBlurPaint);
    }

    // 3. Long diagonal volumetric golden sunbeams sweeping TOP-RIGHT -> DOWN-LEFT
    for (int i = 0; i < 4; i++) {
      final sway = math.sin(t * (0.34 + i * 0.09) + i * 1.4) * 20.0;
      final rayAlpha = (isDark ? 0.075 : 0.095) *
          (0.75 + 0.25 * math.sin(t * 0.65 + i * 1.7)) *
          intensity;

      final angleDeg = 112.0 + i * 14.0;
      final rad = angleDeg * math.pi / 180.0;
      final beamLen = size.height * (0.76 + (i % 2) * 0.14);
      final halfStart = 12.0 + i * 3.0;
      final halfEnd = 42.0 + i * 14.0;

      final dirX = math.cos(rad);
      final dirY = math.sin(rad);
      final perpX = -dirY;
      final perpY = dirX;

      final endCenter = Offset(
        sunCenter.dx + dirX * beamLen + sway * 0.5,
        sunCenter.dy + dirY * beamLen + sway * 0.3,
      );

      final rayPath = Path()
        ..moveTo(sunCenter.dx + perpX * halfStart, sunCenter.dy + perpY * halfStart)
        ..lineTo(sunCenter.dx - perpX * halfStart, sunCenter.dy - perpY * halfStart)
        ..lineTo(endCenter.dx - perpX * halfEnd, endCenter.dy - perpY * halfEnd)
        ..lineTo(endCenter.dx + perpX * halfEnd, endCenter.dy + perpY * halfEnd)
        ..close();

      canvas.drawPath(
        rayPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [
              sunCream.withValues(alpha: rayAlpha * 0.95),
              sunGold.withValues(alpha: rayAlpha * 0.68),
              sunOrange.withValues(alpha: rayAlpha * 0.22),
              Colors.transparent,
            ],
            stops: const [0.0, 0.25, 0.60, 1.0],
          ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
      );
    }

    // 4. Blazing incandescent white-hot Sun core + golden-orange corona
    final coronaRadius = minDim * 0.20 * breath;
    final coronaRect = Rect.fromCircle(center: sunCenter, radius: coronaRadius);
    canvas.drawCircle(
      sunCenter,
      coronaRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            sunWhite.withValues(alpha: (isDark ? 0.92 : 0.96) * intensity),
            sunCream.withValues(alpha: (isDark ? 0.78 : 0.84) * intensity),
            sunYellow.withValues(alpha: (isDark ? 0.42 : 0.52) * intensity),
            sunOrange.withValues(alpha: (isDark ? 0.16 : 0.22) * intensity),
            Colors.transparent,
          ],
          stops: const [0.0, 0.22, 0.46, 0.74, 1.0],
        ).createShader(coronaRect),
    );

    // 5. Realistic translucent photographic lens-flare rings (TOP-RIGHT -> DOWN-LEFT)
    final flareRings = [
      (fx: 0.72, fy: 0.20, r: 24.0, a: 0.14),
      (fx: 0.56, fy: 0.34, r: 14.0, a: 0.11),
      (fx: 0.36, fy: 0.50, r: 40.0, a: 0.085),
      (fx: 0.18, fy: 0.66, r: 22.0, a: 0.075),
    ];
    final ringFillPaint = Paint()
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
    final ringStrokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2);
    for (int i = 0; i < flareRings.length; i++) {
      final fp = flareRings[i];
      final drift = math.sin(t * 0.52 + i * 1.4) * 5.0;
      final center = Offset(
        size.width * fp.fx + drift,
        size.height * fp.fy + drift * 0.7,
      );
      ringFillPaint.color =
          sunYellow.withValues(alpha: fp.a * 0.55 * breath * intensity);
      canvas.drawCircle(center, fp.r, ringFillPaint);

      ringStrokePaint.color =
          sunCream.withValues(alpha: fp.a * 1.15 * breath * intensity);
      canvas.drawCircle(center, fp.r, ringStrokePaint);
    }

    // 6. Warm hot dry-season ambient heat glow pooling at bottom-left
    final heatBottom = Rect.fromLTWH(
      0,
      size.height * 0.68,
      size.width,
      size.height * 0.32,
    );
    final heatPulse = 0.78 + 0.22 * math.sin(t * 1.15);
    canvas.drawRect(
      heatBottom,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.75, 0.95),
          radius: 1.15,
          colors: [
            sunOrange.withValues(
              alpha: (isDark ? 0.13 : 0.12) * heatPulse * intensity,
            ),
            sunGold.withValues(
              alpha: (isDark ? 0.05 : 0.05) * heatPulse * intensity,
            ),
            Colors.transparent,
          ],
          stops: const [0.0, 0.50, 1.0],
        ).createShader(heatBottom),
    );

    // 6. Drifting golden sunlit heat-shimmer motes catching the diagonal sun
    final moteGlow = Paint()
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0);
    final moteCore = Paint()..style = PaintingStyle.fill;
    final moteColor = isDark
        ? const Color(0xFFFDE68A)
        : const Color(0xFFD97706);

    for (final m in _dryMotes) {
      final yNorm = 1.0 - ((m.yOffset + t * m.speed) % 1.08 - 0.04);
      final xPos = (m.x * size.width) +
          math.sin(t * 0.55 + m.phase) * m.driftAmp;
      final yPos = yNorm * size.height;

      final twinkle = 0.50 + 0.50 * math.sin(t * 1.6 + m.phase);
      final alpha = (m.alpha * twinkle * (isDark ? 1.0 : 0.80) * intensity)
          .clamp(0.0, 0.65);
      if (alpha <= 0.01) continue;

      final pos = Offset(xPos, yPos);
      moteGlow.color = sunGold.withValues(alpha: alpha * 0.44);
      canvas.drawCircle(pos, m.radius * 1.75, moteGlow);

      moteCore.color = moteColor.withValues(alpha: alpha);
      canvas.drawCircle(pos, m.radius * 0.85, moteCore);
    }
  }

  // ── SNOW (Realistic Rotating 6-Point Snowflakes + Soft Depth Flurries) ──

  void _paintSnow(Canvas canvas, Size size) {
    final t = elapsedSeconds;

    // 1. Subtle wintry atmospheric mist at the very top edge
    final frostRect = Rect.fromLTWH(0, 0, size.width, size.height * 0.18);
    final frostColor = isDark
        ? const Color(0xFFBAE6FD).withValues(alpha: 0.06 * intensity)
        : const Color(0xFF60A5FA).withValues(alpha: 0.14 * intensity);
    canvas.drawRect(
      frostRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [frostColor, frostColor.withValues(alpha: 0.0)],
        ).createShader(frostRect),
    );

    // 2. Realistic falling snow from top to bottom (crystals + soft bokeh)
    final haloColor = isDark
        ? const Color(0xFFE0F2FE)
        : const Color(0xFF60A5FA);
    final crystalColor = isDark
        ? const Color(0xFFF8FAFC)
        : const Color(0xFF2563EB);
    final haloPaint = Paint()
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2);
    final corePaint = Paint()..style = PaintingStyle.fill;
    final crystalPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (final f in _snowFlakes) {
      final yNorm = (f.yOffset + t * f.speed) % 1.08 - 0.04;
      // Organic double-wave natural breeze sway
      final windSway = math.sin(t * f.swayFreq + f.phase) * f.swayAmp +
          math.cos(t * f.swayFreq * 0.45 + f.phase * 1.7) * (f.swayAmp * 0.35);
      final rawX = (f.x * size.width) + windSway;
      final xPos = ((rawX % size.width) + size.width) % size.width;
      final yPos = yNorm * size.height;

      final topFade = yNorm < 0.05 ? ((yNorm + 0.04) / 0.09).clamp(0.0, 1.0) : 1.0;
      final bottomFade =
          yNorm > 0.88 ? ((1.04 - yNorm) / 0.16).clamp(0.0, 1.0) : 1.0;
      final shimmer = 0.80 + 0.20 * math.sin(t * 1.9 + f.phase);
      final alpha = (f.alpha *
              shimmer *
              topFade *
              bottomFade *
              (isDark ? 0.94 : 0.78) *
              intensity)
          .clamp(0.0, 0.85);
      if (alpha <= 0.01) continue;

      final center = Offset(xPos, yPos);

      if (f.isCrystal) {
        // Soft icy glow behind real 6-arm snowflake crystal
        haloPaint.color = haloColor.withValues(alpha: alpha * 0.26);
        canvas.drawCircle(center, f.radius * 1.25, haloPaint);

        // Draw delicate 6-pointed rotating crystalline snowflake
        final angle0 = f.phase + t * f.rotationSpeed;
        crystalPaint
          ..color = crystalColor.withValues(alpha: alpha)
          ..strokeWidth = (f.radius * 0.19).clamp(0.75, 1.25);

        for (int arm = 0; arm < 6; arm++) {
          final a = angle0 + (arm * math.pi / 3.0);
          final cosA = math.cos(a);
          final sinA = math.sin(a);
          final tip = Offset(
            center.dx + cosA * f.radius,
            center.dy + sinA * f.radius,
          );
          canvas.drawLine(center, tip, crystalPaint);

          // Tiny realistic V-shaped dendritic side branches at 60% of arm
          final midX = center.dx + cosA * (f.radius * 0.60);
          final midY = center.dy + sinA * (f.radius * 0.60);
          final branchLen = f.radius * 0.34;
          final b1 = a + 0.62;
          final b2 = a - 0.62;
          canvas.drawLine(
            Offset(midX, midY),
            Offset(midX + math.cos(b1) * branchLen, midY + math.sin(b1) * branchLen),
            crystalPaint,
          );
          canvas.drawLine(
            Offset(midX, midY),
            Offset(midX + math.cos(b2) * branchLen, midY + math.sin(b2) * branchLen),
            crystalPaint,
          );
        }
      } else {
        // Soft out-of-focus background snow flurry (realistic depth of field)
        haloPaint.color = haloColor.withValues(alpha: alpha * 0.38);
        canvas.drawCircle(center, f.radius * 1.65, haloPaint);

        corePaint.color = crystalColor.withValues(alpha: alpha * 0.90);
        canvas.drawCircle(center, f.radius * 0.82, corePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant SeasonAtmospherePainter oldDelegate) {
    return oldDelegate.elapsedSeconds != elapsedSeconds ||
        oldDelegate.mode != mode ||
        oldDelegate.intensity != intensity ||
        oldDelegate.isDark != isDark;
  }
}
