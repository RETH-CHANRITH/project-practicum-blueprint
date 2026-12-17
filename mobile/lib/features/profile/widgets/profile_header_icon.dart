import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Animated floating Profile header icon matching the smooth floating physics,
/// soft ambient halo, and elastic pop of SavedJobsIcon, ExploreJobsIcon, and
/// JobListIcon. Dynamically adapts per user to Male (♂), Female (♀), or default
/// Profile person icon based on the candidate's selected gender.
class ProfileHeaderIcon extends StatefulWidget {
  final String? gender; // 'male' | 'female' | null
  final double size;

  const ProfileHeaderIcon({
    super.key,
    this.gender,
    this.size = 24,
  });

  @override
  State<ProfileHeaderIcon> createState() => _ProfileHeaderIconState();
}

class _ProfileHeaderIconState extends State<ProfileHeaderIcon>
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
      duration: const Duration(milliseconds: 480),
    );
  }

  @override
  void didUpdateWidget(covariant ProfileHeaderIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gender != widget.gender) {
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
    final normalized = widget.gender?.trim().toLowerCase();

    return AnimatedBuilder(
      animation: Listenable.merge([_floatController, _popController]),
      builder: (context, _) {
        final t = _floatController.value * 2 * math.pi;
        final wave = (math.sin(t) + 1) / 2;
        final floatDy = (wave - 0.5) * -2.6;
        final popBoost = _popController.isAnimating
            ? math.sin(_popController.value * math.pi) * 0.22
            : 0.0;
        final scale = 0.97 + (wave * 0.05) + popBoost;

        return SizedBox(
          width: widget.size + 8,
          height: widget.size + 8,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Soft white ambient glow halo on the Profile hero
              Container(
                width: widget.size + 6,
                height: widget.size + 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Colors.white.withValues(
                        alpha: 0.22 + (wave * 0.12) + (popBoost * 0.5),
                      ),
                      Colors.white.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(0, floatDy),
                child: Transform.scale(
                  scale: scale,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    transitionBuilder: (child, anim) => ScaleTransition(
                      scale: CurvedAnimation(
                        parent: anim,
                        curve: Curves.easeOutBack,
                      ),
                      child: FadeTransition(opacity: anim, child: child),
                    ),
                    child: CustomPaint(
                      key: ValueKey(normalized ?? 'default'),
                      size: Size.square(widget.size),
                      painter: _ProfileGenderGlyphPainter(
                        gender: normalized,
                        wave: wave,
                      ),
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

class _ProfileGenderGlyphPainter extends CustomPainter {
  final String? gender;
  final double wave;

  _ProfileGenderGlyphPainter({
    required this.gender,
    required this.wave,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2.0, w * 0.095)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final softFill = Paint()
      ..color = Colors.white.withValues(alpha: 0.16 + wave * 0.08)
      ..style = PaintingStyle.fill;

    if (gender == 'male') {
      // Crisp ♂ Mars symbol
      final center = Offset(w * 0.41, h * 0.59);
      final radius = w * 0.24;
      canvas.drawCircle(center, radius, softFill);
      canvas.drawCircle(center, radius, stroke);

      final diagStart = Offset(
        center.dx + radius * math.cos(-math.pi / 4),
        center.dy + radius * math.sin(-math.pi / 4),
      );
      final arrowTip = Offset(w * 0.84, h * 0.16);
      canvas.drawLine(diagStart, arrowTip, stroke);

      // Arrowhead wings
      canvas.drawLine(arrowTip, Offset(w * 0.62, h * 0.16), stroke);
      canvas.drawLine(arrowTip, Offset(w * 0.84, h * 0.38), stroke);
      return;
    }

    if (gender == 'female') {
      // Crisp ♀ Venus symbol
      final center = Offset(w * 0.50, h * 0.36);
      final radius = w * 0.24;
      canvas.drawCircle(center, radius, softFill);
      canvas.drawCircle(center, radius, stroke);

      // Vertical stem + horizontal crossbar
      final stemTop = Offset(w * 0.50, center.dy + radius);
      final stemBottom = Offset(w * 0.50, h * 0.88);
      canvas.drawLine(stemTop, stemBottom, stroke);
      canvas.drawLine(
        Offset(w * 0.34, h * 0.75),
        Offset(w * 0.66, h * 0.75),
        stroke,
      );
      return;
    }

    // Default neutral Profile person silhouette (when gender is not set)
    final headCenter = Offset(w * 0.50, h * 0.33);
    final headRadius = w * 0.17;
    canvas.drawCircle(headCenter, headRadius, softFill);
    canvas.drawCircle(headCenter, headRadius, stroke);

    final shoulders = Path()
      ..moveTo(w * 0.20, h * 0.84)
      ..quadraticBezierTo(w * 0.24, h * 0.58, w * 0.50, h * 0.58)
      ..quadraticBezierTo(w * 0.76, h * 0.58, w * 0.80, h * 0.84);
    canvas.drawPath(shoulders, stroke);
  }

  @override
  bool shouldRepaint(covariant _ProfileGenderGlyphPainter oldDelegate) {
    return oldDelegate.gender != gender || oldDelegate.wave != wave;
  }
}
