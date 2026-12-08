import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Animated magnifying-glass + circular sync-arrows icon for the Explore Jobs
/// header. Gently rotates and breathes at rest, and spins briskly with a soft
/// halo whenever a live search is running.
class ExploreJobsIcon extends StatefulWidget {
  final double size;
  final bool isSearching;

  const ExploreJobsIcon({
    super.key,
    this.size = 28,
    this.isSearching = false,
  });

  @override
  State<ExploreJobsIcon> createState() => _ExploreJobsIconState();
}

class _ExploreJobsIconState extends State<ExploreJobsIcon>
    with TickerProviderStateMixin {
  late final AnimationController _spinController;
  late final AnimationController _breatheController;

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: _durationFor(widget.isSearching),
    )..repeat();

    _breatheController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  Duration _durationFor(bool searching) => Duration(
        milliseconds: searching ? 950 : 4200,
      );

  @override
  void didUpdateWidget(covariant ExploreJobsIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isSearching != widget.isSearching) {
      final current = _spinController.value;
      _spinController
        ..stop()
        ..duration = _durationFor(widget.isSearching)
        ..forward(from: current)
        ..repeat();
    }
  }

  @override
  void dispose() {
    _spinController.dispose();
    _breatheController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_spinController, _breatheController]),
      builder: (context, _) {
        // Smooth organic easing during idle, continuous linear spin while searching
        final rawSpin = _spinController.value;
        final angle = widget.isSearching
            ? rawSpin * 2 * math.pi
            : Curves.easeInOutCubic.transform(rawSpin) * 2 * math.pi;

        final breathe = Curves.easeInOut.transform(_breatheController.value);
        final scale = widget.isSearching
            ? 1.0 + (breathe * 0.06)
            : 0.97 + (breathe * 0.05);

        return SizedBox(
          width: widget.size + 8,
          height: widget.size + 8,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Subtle dynamic glow halo
              Container(
                width: widget.size + (widget.isSearching ? 8 : 4),
                height: widget.size + (widget.isSearching ? 8 : 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.primary.withValues(
                        alpha: widget.isSearching
                            ? 0.14 + (breathe * 0.10)
                            : 0.06 + (breathe * 0.05),
                      ),
                      AppColors.primary.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
              Transform.scale(
                scale: scale,
                child: CustomPaint(
                  size: Size.square(widget.size),
                  painter: _ExploreSearchSyncPainter(
                    rotationRadians: angle,
                    isSearching: widget.isSearching,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ExploreSearchSyncPainter extends CustomPainter {
  final double rotationRadians;
  final bool isSearching;

  _ExploreSearchSyncPainter({
    required this.rotationRadians,
    required this.isSearching,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final center = Offset(s * 0.52, s * 0.48);
    final radius = s * 0.36;
    final strokeWidth = s * 0.115;

    final shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color(0xFF60A5FA), // crisp sky blue matching uploaded icon
        Color(0xFF2563EB), // JobMatch signature royal blue
        Color(0xFF0A66FF),
      ],
    ).createShader(Rect.fromLTWH(0, 0, s, s));

    final strokePaint = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    final fillPaint = Paint()
      ..shader = shader
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // 1. Anchored magnifying glass handle (bottom-left, matching uploaded icon)
    const handleAngle = 3 * math.pi / 4; // 135 deg (bottom-left)
    final handleStart = Offset(
      center.dx + (radius - strokeWidth * 0.15) * math.cos(handleAngle),
      center.dy + (radius - strokeWidth * 0.15) * math.sin(handleAngle),
    );
    final handleEnd = Offset(
      center.dx + (radius + s * 0.20) * math.cos(handleAngle),
      center.dy + (radius + s * 0.20) * math.sin(handleAngle),
    );
    canvas.drawLine(handleStart, handleEnd, strokePaint);

    // 2. Rotating dual curved sync arrows forming the magnifying lens
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotationRadians);

    final arcRect = Rect.fromCircle(center: Offset.zero, radius: radius);
    const sweep = math.pi * 0.72;

    // Top-right curved arrow (pointing counter-clockwise to top-left)
    const topStart = -math.pi * 0.06;
    canvas.drawArc(arcRect, topStart, -sweep, false, strokePaint);
    _drawArrowHead(
      canvas: canvas,
      radius: radius,
      tipAngle: topStart - sweep - 0.10,
      clockwise: false,
      headSize: s * 0.21,
      paint: fillPaint,
    );

    // Bottom-left curved arrow (pointing counter-clockwise to bottom-right)
    const bottomStart = math.pi * 0.94;
    canvas.drawArc(arcRect, bottomStart, -sweep, false, strokePaint);
    _drawArrowHead(
      canvas: canvas,
      radius: radius,
      tipAngle: bottomStart - sweep - 0.10,
      clockwise: false,
      headSize: s * 0.21,
      paint: fillPaint,
    );

    canvas.restore();
  }

  void _drawArrowHead({
    required Canvas canvas,
    required double radius,
    required double tipAngle,
    required bool clockwise,
    required double headSize,
    required Paint paint,
  }) {
    final tip = Offset(
      radius * math.cos(tipAngle),
      radius * math.sin(tipAngle),
    );
    // Tangent vector along the circle in the direction of the arrow
    final tangentAngle = tipAngle + (clockwise ? math.pi / 2 : -math.pi / 2);

    final back1 = Offset(
      tip.dx - headSize * math.cos(tangentAngle - 0.62),
      tip.dy - headSize * math.sin(tangentAngle - 0.62),
    );
    final back2 = Offset(
      tip.dx - headSize * math.cos(tangentAngle + 0.62),
      tip.dy - headSize * math.sin(tangentAngle + 0.62),
    );

    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(back1.dx, back1.dy)
      ..lineTo(back2.dx, back2.dy)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ExploreSearchSyncPainter oldDelegate) =>
      oldDelegate.rotationRadians != rotationRadians ||
      oldDelegate.isSearching != isSearching;
}
