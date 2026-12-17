import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Animated clipboard checklist icon for the Job List header, matching the
/// dynamic floating physics and soft ambient halo of SavedJobsIcon and
/// ExploreJobsIcon. Gently floats and ripples its checklist lines at rest,
/// and pulses smoothly whenever jobs are loading.
class JobListIcon extends StatefulWidget {
  final double size;
  final bool isLoading;

  const JobListIcon({
    super.key,
    this.size = 26,
    this.isLoading = false,
  });

  @override
  State<JobListIcon> createState() => _JobListIconState();
}

class _JobListIconState extends State<JobListIcon>
    with TickerProviderStateMixin {
  late final AnimationController _floatController;
  late final AnimationController _waveController;

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();

    _waveController = AnimationController(
      vsync: this,
      duration: _waveDuration(widget.isLoading),
    )..repeat();
  }

  Duration _waveDuration(bool loading) => Duration(
        milliseconds: loading ? 1050 : 2800,
      );

  @override
  void didUpdateWidget(covariant JobListIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isLoading != widget.isLoading) {
      final current = _waveController.value;
      _waveController
        ..stop()
        ..duration = _waveDuration(widget.isLoading)
        ..forward(from: current)
        ..repeat();
    }
  }

  @override
  void dispose() {
    _floatController.dispose();
    _waveController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;

    return AnimatedBuilder(
      animation: Listenable.merge([_floatController, _waveController]),
      builder: (context, _) {
        final t = _floatController.value * 2 * math.pi;
        final wave = (math.sin(t) + 1) / 2;
        final floatDy = (wave - 0.5) * -2.6;
        final scale = widget.isLoading
            ? 0.99 + (wave * 0.06)
            : 0.97 + (wave * 0.045);

        return SizedBox(
          width: widget.size + 8,
          height: widget.size + 8,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Soft radial ambient glow matching Saved & Explore icons
              Container(
                width: widget.size + (widget.isLoading ? 8 : 5),
                height: widget.size + (widget.isLoading ? 8 : 5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      accent.withValues(
                        alpha: (widget.isLoading ? 0.16 : 0.09) + (wave * 0.06),
                      ),
                      accent.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(0, floatDy),
                child: Transform.scale(
                  scale: scale,
                  child: CustomPaint(
                    size: Size.square(widget.size),
                    painter: _JobClipboardPainter(
                      linePhase: _waveController.value,
                      isDark: isDark,
                      accent: accent,
                    ),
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

class _JobClipboardPainter extends CustomPainter {
  final double linePhase;
  final bool isDark;
  final Color accent;

  _JobClipboardPainter({
    required this.linePhase,
    required this.isDark,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Outer clipboard board with subtle JobMatch blue gradient
    final boardRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.14, h * 0.16, w * 0.72, h * 0.78),
      Radius.circular(w * 0.16),
    );
    final boardPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          accent,
          Color.lerp(accent, const Color(0xFF38BDF8), 0.28) ?? AppColors.primary,
        ],
      ).createShader(boardRect.outerRect);
    canvas.drawRRect(boardRect, boardPaint);

    // 2. Inner crisp paper sheet
    final paperRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.24, h * 0.27, w * 0.52, h * 0.57),
      Radius.circular(w * 0.09),
    );
    final paperPaint = Paint()
      ..color = isDark ? const Color(0xFFF1F5F9) : Colors.white;
    canvas.drawRRect(paperRect, paperPaint);

    // 3. Top metallic-blue clipboard clip
    final clipRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.34, h * 0.08, w * 0.32, h * 0.18),
      Radius.circular(w * 0.08),
    );
    final clipPaint = Paint()
      ..color = Color.lerp(accent, const Color(0xFF0A398F), 0.35) ?? accent;
    canvas.drawRRect(clipRect, clipPaint);

    // Inner clip notch highlight
    final notchPaint = Paint()..color = Colors.white.withValues(alpha: 0.85);
    canvas.drawCircle(Offset(w * 0.50, h * 0.155), w * 0.036, notchPaint);

    // 4. Three animated checklist rows (dot + gliding line width)
    const rowYs = [0.42, 0.555, 0.69];
    const baseLengths = [0.27, 0.23, 0.25];
    final dotPaint = Paint()..color = accent;
    final linePaint = Paint()
      ..strokeWidth = math.max(1.8, w * 0.075)
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < 3; i++) {
      final y = h * rowYs[i];
      // Staggered phase wave across the 3 checklist items
      final phase = ((linePhase * 2 * math.pi) - (i * 0.85));
      final pulse = (math.sin(phase) + 1) / 2; // 0..1

      // Bullet dot
      final dotRadius = w * (0.036 + pulse * 0.012);
      canvas.drawCircle(Offset(w * 0.34, y), dotRadius, dotPaint);

      // Animated checklist bar
      linePaint.color = accent.withValues(alpha: 0.55 + pulse * 0.45);
      final startX = w * 0.43;
      final endX = startX + w * (baseLengths[i] - 0.03 + pulse * 0.045);
      canvas.drawLine(Offset(startX, y), Offset(endX, y), linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _JobClipboardPainter oldDelegate) {
    return oldDelegate.linePhase != linePhase ||
        oldDelegate.isDark != isDark ||
        oldDelegate.accent != accent;
  }
}
