import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Deep cosmic atmosphere behind the splash hero: JobMatch space blue-to-teal
/// gradient, soft aurora bloom, inward-drifting stardust, and sweeping
/// constellation orbit arcs inspired by planetary zoom intros.
class CosmicBackdrop extends StatelessWidget {
  final Animation<double> progress;

  const CosmicBackdrop({super.key, required this.progress});

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: progress,
        builder: (context, _) {
          return CustomPaint(
            painter: _CosmicBackdropPainter(t: progress.value.clamp(0.0, 1.0)),
            size: Size.infinite,
          );
        },
      ),
    );
  }
}

class _StarSpec {
  final double angle;
  final double radiusFactor;
  final double baseSize;
  final double phase;
  final double driftSpeed;
  final Color color;

  const _StarSpec({
    required this.angle,
    required this.radiusFactor,
    required this.baseSize,
    required this.phase,
    required this.driftSpeed,
    required this.color,
  });
}

class _CosmicBackdropPainter extends CustomPainter {
  final double t;

  _CosmicBackdropPainter({required this.t});

  static final List<_StarSpec> _stars = _generateStars();

  static List<_StarSpec> _generateStars() {
    final rng = math.Random(2026);
    const palette = [
      Color(0xFFFFFFFF),
      Color(0xFFA5F3FC),
      Color(0xFF6EE7B7),
      Color(0xFF93C5FD),
    ];
    return List.generate(42, (i) {
      return _StarSpec(
        angle: rng.nextDouble() * math.pi * 2,
        radiusFactor: 0.14 + rng.nextDouble() * 0.56,
        baseSize: 1.1 + rng.nextDouble() * 2.1,
        phase: rng.nextDouble() * math.pi * 2,
        driftSpeed: 0.04 + rng.nextDouble() * 0.08,
        color: palette[i % palette.length],
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = Offset(size.width * 0.5, size.height * 0.44);
    final maxDim = math.max(size.width, size.height);

    // 1. Deep cosmic gradient anchored in JobMatch ocean blue & emerald night.
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF040D1E),
          Color(0xFF071E3D),
          Color(0xFF09364C),
          Color(0xFF064446),
        ],
        stops: [0.0, 0.36, 0.72, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    // 2. Soft moving nebula glow behind Earth / Cambodia hero.
    final auroraShift = math.sin(t * math.pi) * 18.0;
    final blueGlow = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF0072FF).withValues(alpha: 0.28),
          const Color(0xFF0072FF).withValues(alpha: 0.0),
        ],
      ).createShader(
        Rect.fromCircle(
          center: center.translate(-auroraShift, -40),
          radius: maxDim * 0.42,
        ),
      );
    canvas.drawRect(rect, blueGlow);

    final emeraldGlow = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF00D26A).withValues(alpha: 0.22),
          const Color(0xFF00D26A).withValues(alpha: 0.0),
        ],
      ).createShader(
        Rect.fromCircle(
          center: center.translate(auroraShift, 64),
          radius: maxDim * 0.38,
        ),
      );
    canvas.drawRect(rect, emeraldGlow);

    // 3. Sweeping constellation orbit arcs.
    _drawOrbitArcs(canvas, center, math.min(size.width, size.height));

    // 4. Twinkling stardust subtly drifting inward as the camera zooms in.
    for (final star in _stars) {
      final zoomPull = star.radiusFactor * (1.0 - t * star.driftSpeed * 1.6);
      final theta = star.angle + t * 0.14;
      final r = zoomPull * maxDim;
      final pos = Offset(
        center.dx + math.cos(theta) * r,
        center.dy + math.sin(theta) * r * 1.08,
      );

      if (!rect.inflate(16).contains(pos)) continue;

      final twinkle = 0.42 + 0.58 * (0.5 + 0.5 * math.sin(t * math.pi * 4 + star.phase));
      final glowRadius = star.baseSize * (1.8 + twinkle * 1.4);

      canvas.drawCircle(
        pos,
        glowRadius,
        Paint()
          ..color = star.color.withValues(alpha: 0.16 * twinkle)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(
        pos,
        star.baseSize * (0.65 + 0.35 * twinkle),
        Paint()..color = star.color.withValues(alpha: 0.72 * twinkle),
      );
    }
  }

  void _drawOrbitArcs(Canvas canvas, Offset center, double minDim) {
    final orbitConfigs = [
      (radius: minDim * 0.36, tilt: -0.26, speed: 0.65, alpha: 0.16),
      (radius: minDim * 0.50, tilt: 0.22, speed: -0.45, alpha: 0.12),
      (radius: minDim * 0.66, tilt: -0.14, speed: 0.30, alpha: 0.08),
    ];

    for (final cfg in orbitConfigs) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(cfg.tilt + t * cfg.speed * 0.35);

      final oval = Rect.fromCenter(
        center: Offset.zero,
        width: cfg.radius * 2.0,
        height: cfg.radius * 1.56,
      );

      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..shader = SweepGradient(
          transform: GradientRotation(t * math.pi * 1.5 * cfg.speed),
          colors: [
            Colors.white.withValues(alpha: 0.0),
            const Color(0xFF7DD3FC).withValues(alpha: cfg.alpha),
            const Color(0xFF5EEAD4).withValues(alpha: cfg.alpha * 1.35),
            Colors.white.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.35, 0.68, 1.0],
        ).createShader(oval);
      canvas.drawOval(oval, ringPaint);

      // Orbiting satellite spark along the ellipse.
      final nodeAngle = t * math.pi * 1.5 * cfg.speed + cfg.radius;
      final nodePos = Offset(
        math.cos(nodeAngle) * (cfg.radius),
        math.sin(nodeAngle) * (cfg.radius * 0.78),
      );
      canvas.drawCircle(
        nodePos,
        2.2,
        Paint()
          ..color = const Color(0xFF99F6E4).withValues(alpha: cfg.alpha * 3.8),
      );

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _CosmicBackdropPainter oldDelegate) =>
      oldDelegate.t != t;
}
