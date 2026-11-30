import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Shared JobMatch brand blue-to-jade-mint gradient background with smoothly
/// flowing concentric wave arcs, reused across all Auth screens.
class AuthGradientBackdrop extends StatefulWidget {
  final Offset waveOriginFactor;
  final Widget? child;

  const AuthGradientBackdrop({
    super.key,
    this.waveOriginFactor = const Offset(0.62, 0.88),
    this.child,
  });

  @override
  State<AuthGradientBackdrop> createState() => _AuthGradientBackdropState();
}

class _AuthGradientBackdropState extends State<AuthGradientBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveController;

  static const Color _mintAccent = Color(0xFF3EC198);

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 7000),
    )..repeat();
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary,
            Color(0xFF1A96E8),
            _mintAccent,
          ],
          stops: [0.0, 0.50, 1.0],
        ),
      ),
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _waveController,
          builder: (context, child) {
            return CustomPaint(
              painter: _ConcentricWavePainter(
                originFactor: widget.waveOriginFactor,
                phase: _waveController.value,
              ),
              child: child,
            );
          },
          child: widget.child,
        ),
      ),
    );
  }
}

/// Top gradient banner with flowing concentric waves and a sleek translucent
/// Back pill action, themed in JobMatch Cambodia's brand palette.
class AuthWaveHeader extends StatelessWidget {
  final VoidCallback? onBack;
  final double height;

  const AuthWaveHeader({
    super.key,
    this.onBack,
    this.height = 204,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: AuthGradientBackdrop(
        child: SafeArea(
          bottom: false,
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 16, top: 10),
              child: Material(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onBack,
                  child: const Padding(
                    padding: EdgeInsets.fromLTRB(8, 7, 14, 7),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.chevron_left_rounded,
                          size: 20,
                          color: Colors.white,
                        ),
                        SizedBox(width: 2),
                        Text(
                          'Back',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConcentricWavePainter extends CustomPainter {
  final Offset originFactor;
  final double phase;

  const _ConcentricWavePainter({
    required this.originFactor,
    required this.phase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(
      size.width * originFactor.dx,
      size.height * originFactor.dy,
    );
    final maxRadius =
        math.sqrt(size.width * size.width + size.height * size.height) * 1.15;
    const step = 12.5;

    // Subtle soft glowing halo near wave center for depth.
    canvas.drawCircle(
      center,
      size.width * 0.42,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.12),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCircle(center: center, radius: size.width * 0.42),
        ),
    );

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05;

    final shift = phase * step;
    for (double baseR = 24; baseR < maxRadius; baseR += step) {
      final r = baseR + shift;
      final t = (r / maxRadius).clamp(0.0, 1.0);
      paint.color = Colors.white.withValues(alpha: 0.17 * (1.0 - t * 0.62));
      canvas.drawCircle(center, r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ConcentricWavePainter oldDelegate) =>
      oldDelegate.originFactor != originFactor || oldDelegate.phase != phase;
}
