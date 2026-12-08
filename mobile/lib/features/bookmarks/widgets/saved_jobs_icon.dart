import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Animated floating heart over a rounded base bar for the Saved Jobs header,
/// matching the user's outline heart-on-dock icon with smooth floating physics,
/// subtle heartbeat pulse, and an elastic pop whenever savedCount increases.
class SavedJobsIcon extends StatefulWidget {
  final double size;
  final int savedCount;

  const SavedJobsIcon({
    super.key,
    this.size = 26,
    this.savedCount = 0,
  });

  @override
  State<SavedJobsIcon> createState() => _SavedJobsIconState();
}

class _SavedJobsIconState extends State<SavedJobsIcon>
    with TickerProviderStateMixin {
  late final AnimationController _floatController;
  late final AnimationController _popController;

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();

    _popController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  void didUpdateWidget(covariant SavedJobsIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.savedCount > oldWidget.savedCount) {
      _popController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _floatController.dispose();
    _popController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_floatController, _popController]),
      builder: (context, _) {
        final t = _floatController.value * 2 * math.pi;
        // Smooth floating vertical wave (0..1)
        final wave = (math.sin(t) + 1) / 2;
        final floatDy = (wave - 0.5) * -3.2;

        // Subtle heartbeat scale + elastic pop when a job is newly saved
        final popCurve = _popController.isAnimating
            ? math.sin(_popController.value * math.pi) * 0.22
            : 0.0;
        final heartScale = 0.97 + (wave * 0.05) + popCurve;

        // Base bar narrows slightly as heart floats up (realistic hover shadow)
        final barWidthFactor = 1.0 - (wave * 0.14);

        final hasSaved = widget.savedCount > 0;

        return SizedBox(
          width: widget.size + 8,
          height: widget.size + 8,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Soft ambient glow behind the heart
              Container(
                width: widget.size + 6,
                height: widget.size + 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.primary.withValues(
                        alpha: (hasSaved ? 0.11 : 0.06) +
                            (wave * 0.05) +
                            (popCurve * 0.4),
                      ),
                      AppColors.primary.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
              CustomPaint(
                size: Size.square(widget.size),
                painter: _SavedHeartDockPainter(
                  floatDy: floatDy,
                  heartScale: heartScale,
                  barWidthFactor: barWidthFactor,
                  hasSaved: hasSaved,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SavedHeartDockPainter extends CustomPainter {
  final double floatDy;
  final double heartScale;
  final double barWidthFactor;
  final bool hasSaved;

  _SavedHeartDockPainter({
    required this.floatDy,
    required this.heartScale,
    required this.barWidthFactor,
    required this.hasSaved,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final strokeWidth = s * 0.095;

    final shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color(0xFF60A5FA),
        Color(0xFF2563EB),
        Color(0xFF0A66FF),
      ],
    ).createShader(Rect.fromLTWH(0, 0, s, s));

    final strokePaint = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // 1. Rounded horizontal base bar at bottom (anchored, breathes subtly)
    final barY = s * 0.90;
    final halfBar = (s * 0.27) * barWidthFactor;
    final barPaint = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawLine(
      Offset(s * 0.50 - halfBar, barY),
      Offset(s * 0.50 + halfBar, barY),
      barPaint,
    );

    // 2. Crisp outlined heart floating above the bar
    canvas.save();
    final heartCenter = Offset(s * 0.50, s * 0.43 + floatDy);
    canvas.translate(heartCenter.dx, heartCenter.dy);
    canvas.scale(heartScale);

    final w = s * 0.80;
    final h = s * 0.68;

    final heartPath = Path()
      ..moveTo(0, h * 0.48)
      ..cubicTo(
        -w * 0.52,
        h * 0.14,
        -w * 0.58,
        -h * 0.34,
        -w * 0.25,
        -h * 0.46,
      )
      ..cubicTo(
        -w * 0.10,
        -h * 0.51,
        -w * 0.02,
        -h * 0.40,
        0,
        -h * 0.31,
      )
      ..cubicTo(
        w * 0.02,
        -h * 0.40,
        w * 0.10,
        -h * 0.51,
        w * 0.25,
        -h * 0.46,
      )
      ..cubicTo(
        w * 0.58,
        -h * 0.34,
        w * 0.52,
        h * 0.14,
        0,
        h * 0.48,
      )
      ..close();

    if (hasSaved) {
      final softFill = Paint()
        ..color = AppColors.primary.withValues(alpha: 0.10)
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
      canvas.drawPath(heartPath, softFill);
    }

    canvas.drawPath(heartPath, strokePaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SavedHeartDockPainter oldDelegate) =>
      oldDelegate.floatDy != floatDy ||
      oldDelegate.heartScale != heartScale ||
      oldDelegate.barWidthFactor != barWidthFactor ||
      oldDelegate.hasSaved != hasSaved;
}
