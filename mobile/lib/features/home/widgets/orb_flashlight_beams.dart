import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Dark-mode dual-eye flashlight beams ("ពិល") with continuous 60/120fps
/// spring-damped tracking (zero keystroke stutter) that shine from both eyes
/// of [GreetingAvatarOrb] and cleanly illuminate the full Home Search bar pill.
class OrbFlashlightBeams extends StatefulWidget {
  final bool isActive;
  final double typingProgress; // 0.0 (left of search bar) .. 1.0 (right)
  final Color accentColor;
  final Offset orbCenter;
  final double orbSize;

  const OrbFlashlightBeams({
    super.key,
    required this.isActive,
    required this.typingProgress,
    required this.accentColor,
    required this.orbCenter,
    this.orbSize = 46,
  });

  @override
  State<OrbFlashlightBeams> createState() => _OrbFlashlightBeamsState();
}

class _OrbFlashlightBeamsState extends State<OrbFlashlightBeams>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;

  double _intensity = 0.0;
  double _progress = 0.0;
  double _shimmerPhase = 0.0;

  @override
  void initState() {
    super.initState();
    _intensity = widget.isActive ? 1.0 : 0.0;
    _progress = widget.typingProgress.clamp(0.0, 1.0);
    _ticker = createTicker(_onTick);
    if (widget.isActive) {
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(covariant OrbFlashlightBeams oldWidget) {
    super.didUpdateWidget(oldWidget);
    final needsMotion = widget.isActive ||
        _intensity > 0.002 ||
        (widget.typingProgress.clamp(0.0, 1.0) - _progress).abs() > 0.002;
    if (needsMotion && !_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = _lastElapsed == Duration.zero
        ? 1 / 60.0
        : ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.001, 0.05);
    _lastElapsed = elapsed;

    final targetIntensity = widget.isActive ? 1.0 : 0.0;
    final targetProgress = widget.typingProgress.clamp(0.0, 1.0);

    // Frame-rate-independent exponential smoothing (silky at 60Hz & 120Hz ProMotion)
    final intensityAlpha = 1.0 - math.exp(-(widget.isActive ? 9.5 : 12.0) * dt);
    final progressAlpha = 1.0 - math.exp(-13.5 * dt);

    _intensity += (targetIntensity - _intensity) * intensityAlpha;
    _progress += (targetProgress - _progress) * progressAlpha;
    _shimmerPhase = (_shimmerPhase + dt * 2.4) % (math.pi * 2);

    if (!widget.isActive && _intensity < 0.003) {
      _intensity = 0.0;
      _ticker.stop();
    }

    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_intensity <= 0.003) return const SizedBox.shrink();

    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _DualEyeFlashlightPainter(
            intensity: _intensity,
            progress: _progress,
            shimmerPhase: _shimmerPhase,
            accentColor: widget.accentColor,
            orbCenter: widget.orbCenter,
            orbSize: widget.orbSize,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _DualEyeFlashlightPainter extends CustomPainter {
  final double intensity;
  final double progress;
  final double shimmerPhase;
  final Color accentColor;
  final Offset orbCenter;
  final double orbSize;

  _DualEyeFlashlightPainter({
    required this.intensity,
    required this.progress,
    required this.shimmerPhase,
    required this.accentColor,
    required this.orbCenter,
    required this.orbSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (intensity <= 0.003 || size.width <= 0) return;

    // Subtle organic breathing on the flashlight brightness (0.94 .. 1.04)
    final breathe = 0.96 + 0.05 * math.sin(shimmerPhase);
    final effectiveIntensity = (intensity * breathe).clamp(0.0, 1.0);

    // Match the exact head lean, tilt & gaze sweep of GreetingAvatarOrb
    final headDx = (1.5 + 4.5 * progress) * intensity;
    final headDy = 2.8 * intensity;
    final headTiltZ = (0.04 - 0.26 * progress) * intensity;

    final eyeShiftX = (-0.02 + 0.24 * progress) * orbSize;
    final eyeShiftY = orbSize * 0.14;
    final eyeSep = orbSize * 0.155;

    final cosT = math.cos(headTiltZ);
    final sinT = math.sin(headTiltZ);
    Offset rotateLocal(double lx, double ly) {
      return Offset(
        orbCenter.dx + headDx + (lx * cosT - ly * sinT),
        orbCenter.dy + headDy + (lx * sinT + ly * cosT),
      );
    }

    final leftEye = rotateLocal(-eyeSep + eyeShiftX, eyeShiftY);
    final rightEye = rotateLocal(eyeSep + eyeShiftX, eyeShiftY);

    // Exact Search bar rounded pill geometry (matches HomeSearchBar padding & size)
    const searchLeft = 20.0;
    final searchRight = math.max(searchLeft + 120.0, size.width - 86.0);
    final searchTop = orbCenter.dy + (orbSize / 2) + 16.0;
    const searchHeight = 54.0;
    final searchBottom = searchTop + searchHeight;
    final searchRect = Rect.fromLTRB(
      searchLeft,
      searchTop,
      searchRight,
      searchBottom,
    );
    final searchRRect = RRect.fromRectAndRadius(
      searchRect,
      const Radius.circular(18),
    );

    // Aim cleanly across the full typing span of the Search bar
    final cursorMinX = searchLeft + 48.0;
    final cursorMaxX = math.max(cursorMinX + 40.0, searchRight - 42.0);
    final targetX = cursorMinX + (cursorMaxX - cursorMinX) * progress;

    // Cool luminous flashlight palette
    final beamCore = Color.lerp(Colors.white, const Color(0xFFBAE6FD), 0.30)!;
    final beamMid = Color.lerp(accentColor, const Color(0xFF38BDF8), 0.55)!;

    // 1. Volumetric dual-eye beams reaching all the way to the bottom of the Search bar
    _drawBeamCone(
      canvas: canvas,
      origin: leftEye,
      target: Offset(targetX - 14, searchBottom + 2),
      spreadHalfWidth: 44.0,
      beamCore: beamCore,
      beamMid: beamMid,
      eff: effectiveIntensity,
    );
    _drawBeamCone(
      canvas: canvas,
      origin: rightEye,
      target: Offset(targetX + 14, searchBottom + 2),
      spreadHalfWidth: 44.0,
      beamCore: beamCore,
      beamMid: beamMid,
      eff: effectiveIntensity,
    );

    // 2. Clipped full-fit interior illumination inside the Search bar pill
    canvas.save();
    canvas.clipRRect(searchRRect);

    // Wide full-height glow filling the Search bar around the active typing area
    final fillRect = Rect.fromCenter(
      center: Offset(targetX, searchTop + searchHeight * 0.50),
      width: 220.0 * (0.75 + 0.25 * intensity),
      height: searchHeight * 1.45,
    );
    final fillPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          beamCore.withValues(alpha: 0.22 * effectiveIntensity),
          beamMid.withValues(alpha: 0.14 * effectiveIntensity),
          beamMid.withValues(alpha: 0.04 * effectiveIntensity),
          beamMid.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.42, 0.78, 1.0],
      ).createShader(fillRect);
    canvas.drawRect(searchRect, fillPaint);

    // Soft glass highlight along the top inner edge of the Search bar
    final rimRect = Rect.fromCenter(
      center: Offset(targetX, searchTop + 1.5),
      width: 170.0,
      height: 10.0,
    );
    final rimPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.48 * effectiveIntensity),
          beamCore.withValues(alpha: 0.18 * effectiveIntensity),
          beamMid.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.5, 1.0],
      ).createShader(rimRect);
    canvas.drawOval(rimRect, rimPaint);
    canvas.restore();

    // 3. Subtle glowing border highlight around the Search bar pill
    final borderGlowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..shader = RadialGradient(
        center: Alignment(
          ((targetX - searchRect.center.dx) / (searchRect.width / 2))
              .clamp(-1.0, 1.0),
          -1.0,
        ),
        radius: 1.15,
        colors: [
          beamCore.withValues(alpha: 0.65 * effectiveIntensity),
          beamMid.withValues(alpha: 0.26 * effectiveIntensity),
          beamMid.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(searchRect);
    canvas.drawRRect(searchRRect, borderGlowPaint);

    // 4. Crisp luminous eye-lens flares right on both eyes
    for (final eye in [leftEye, rightEye]) {
      final flareRect = Rect.fromCircle(center: eye, radius: 11);
      final flarePaint = Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.95 * effectiveIntensity),
            beamCore.withValues(alpha: 0.52 * effectiveIntensity),
            beamMid.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.42, 1.0],
        ).createShader(flareRect);
      canvas.drawCircle(eye, 11, flarePaint);
    }
  }

  void _drawBeamCone({
    required Canvas canvas,
    required Offset origin,
    required Offset target,
    required double spreadHalfWidth,
    required Color beamCore,
    required Color beamMid,
    required double eff,
  }) {
    final tip = Offset.lerp(origin, target, 0.30 + 0.70 * intensity)!;

    final dx = tip.dx - origin.dx;
    final dy = tip.dy - origin.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1.0) return;

    final px = -dy / len;
    final py = dx / len;

    const originHalf = 2.8;
    final tipHalf = spreadHalfWidth * (0.65 + 0.35 * intensity);

    final path = Path()
      ..moveTo(origin.dx - px * originHalf, origin.dy - py * originHalf)
      ..lineTo(origin.dx + px * originHalf, origin.dy + py * originHalf)
      ..lineTo(tip.dx + px * tipHalf, tip.dy + py * tipHalf)
      ..lineTo(tip.dx - px * tipHalf, tip.dy - py * tipHalf)
      ..close();

    final outerPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          beamCore.withValues(alpha: 0.42 * eff),
          beamMid.withValues(alpha: 0.22 * eff),
          beamMid.withValues(alpha: 0.08 * eff),
          beamMid.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.38, 0.78, 1.0],
      ).createShader(path.getBounds())
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawPath(path, outerPaint);

    // Bright inner core ray
    final innerHalf = tipHalf * 0.40;
    final innerPath = Path()
      ..moveTo(origin.dx - px * 1.4, origin.dy - py * 1.4)
      ..lineTo(origin.dx + px * 1.4, origin.dy + py * 1.4)
      ..lineTo(tip.dx + px * innerHalf, tip.dy + py * innerHalf)
      ..lineTo(tip.dx - px * innerHalf, tip.dy - py * innerHalf)
      ..close();

    final innerPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.56 * eff),
          beamCore.withValues(alpha: 0.22 * eff),
          beamMid.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.48, 1.0],
      ).createShader(innerPath.getBounds())
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawPath(innerPath, innerPaint);
  }

  @override
  bool shouldRepaint(covariant _DualEyeFlashlightPainter oldDelegate) {
    return oldDelegate.intensity != intensity ||
        oldDelegate.progress != progress ||
        oldDelegate.shimmerPhase != shimmerPhase ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.orbCenter != orbCenter;
  }
}
