import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Emotional states for the animated JobMatch AI Robot mascot.
enum AiRobotEmotion {
  happy,
  excited,
  wink,
  love,
  surprised,
  thinking,
}

/// Expressive, custom-painted AI robot mascot matching the JobMatch robot icon:
/// soft ice-blue rounded head, dark navy antenna/ears/visor, blinking & emotive
/// eyes/mouth, gentle floating motion, and optional bouncing 3-dot wave.
class AiRobotAvatar extends StatefulWidget {
  final double size;
  final AiRobotEmotion emotion;
  final bool showThinkingDots;
  final bool autoExpress;

  const AiRobotAvatar({
    super.key,
    this.size = 48,
    this.emotion = AiRobotEmotion.happy,
    this.showThinkingDots = false,
    this.autoExpress = true,
  });

  @override
  State<AiRobotAvatar> createState() => _AiRobotAvatarState();
}

class _AiRobotAvatarState extends State<AiRobotAvatar>
    with TickerProviderStateMixin {
  late final AnimationController _floatController;
  late final AnimationController _blinkController;
  Timer? _blinkTimer;
  Timer? _moodTimer;
  AiRobotEmotion? _temporaryMood;

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();

    _blinkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
    );

    _moodIndex = _rng.nextInt(_idleMoodCycle.length);
    _temporaryMood = _idleMoodCycle[_moodIndex];
    _scheduleNextBlink();
    if (widget.autoExpress) {
      _scheduleMoodCycle();
    }
  }

  void _scheduleNextBlink() {
    _blinkTimer?.cancel();
    final delayMs = 2600 + math.Random().nextInt(2200);
    _blinkTimer = Timer(Duration(milliseconds: delayMs), () async {
      if (!mounted) return;
      if (_effectiveEmotion != AiRobotEmotion.thinking &&
          _effectiveEmotion != AiRobotEmotion.excited) {
        await _blinkController.forward();
        if (!mounted) return;
        await _blinkController.reverse();
      }
      if (mounted) _scheduleNextBlink();
    });
  }

  static const List<AiRobotEmotion> _idleMoodCycle = [
    AiRobotEmotion.happy,
    AiRobotEmotion.wink,
    AiRobotEmotion.excited,
    AiRobotEmotion.love,
    AiRobotEmotion.surprised,
  ];
  final math.Random _rng = math.Random();
  late int _moodIndex;

  void _scheduleMoodCycle() {
    _moodTimer?.cancel();
    final waitMs = 2400 + _rng.nextInt(1800);
    _moodTimer = Timer(Duration(milliseconds: waitMs), () {
      if (!mounted) return;
      if (widget.emotion != AiRobotEmotion.thinking) {
        final step = 1 + _rng.nextInt(_idleMoodCycle.length - 1);
        _moodIndex = (_moodIndex + step) % _idleMoodCycle.length;
        final next = _idleMoodCycle[_moodIndex];
        setState(() => _temporaryMood = next);
      }
      _scheduleMoodCycle();
    });
  }

  AiRobotEmotion get _effectiveEmotion =>
      widget.emotion == AiRobotEmotion.thinking
          ? AiRobotEmotion.thinking
          : (_temporaryMood ?? widget.emotion);

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _moodTimer?.cancel();
    _floatController.dispose();
    _blinkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final totalHeight =
        widget.showThinkingDots ? widget.size * 1.16 : widget.size;

    return SizedBox(
      width: widget.size,
      height: totalHeight,
      child: AnimatedBuilder(
        animation: Listenable.merge([_floatController, _blinkController]),
        builder: (context, _) {
          final phase = _floatController.value * 2 * math.pi;
          final bobY = math.sin(phase) * (widget.size * 0.032);
          final tilt = math.sin(phase * 0.5) * 0.035;

          return Transform.translate(
            offset: Offset(0, bobY),
            child: Transform.rotate(
              angle: tilt,
              child: CustomPaint(
                size: Size(widget.size, totalHeight),
                painter: _AiRobotPainter(
                  emotion: _effectiveEmotion,
                  blinkProgress: _blinkController.value,
                  phase: phase,
                  showThinkingDots: widget.showThinkingDots,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AiRobotPainter extends CustomPainter {
  final AiRobotEmotion emotion;
  final double blinkProgress;
  final double phase;
  final bool showThinkingDots;

  const _AiRobotPainter({
    required this.emotion,
    required this.blinkProgress,
    required this.phase,
    required this.showThinkingDots,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final cx = s / 2;
    final headCy = s * 0.53;
    final headRx = s * 0.36;
    final headRy = s * 0.31;

    final darkNavy = Paint()..color = const Color(0xFF0F1D32);
    final headFill = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF3F8FF), Color(0xFFDCE8F8)],
      ).createShader(
        Rect.fromCenter(
          center: Offset(cx, headCy),
          width: headRx * 2,
          height: headRy * 2,
        ),
      );

    // 1. Antenna stem & glowing tip
    final antennaSwing = math.sin(phase) * (s * 0.015);
    final stemPaint = Paint()
      ..color = const Color(0xFF0F1D32)
      ..strokeWidth = s * 0.032
      ..strokeCap = StrokeCap.round;
    final tipCenter = Offset(cx + antennaSwing, headCy - headRy - s * 0.09);
    canvas.drawLine(
      Offset(cx, headCy - headRy + s * 0.02),
      tipCenter,
      stemPaint,
    );
    final tipPaint = Paint()
      ..color = emotion == AiRobotEmotion.thinking
          ? const Color(0xFF3B82F6)
          : const Color(0xFF0F1D32);
    canvas.drawCircle(tipCenter, s * 0.042, tipPaint);

    // 2. Left & right ear pods
    final earW = s * 0.095;
    final earH = s * 0.19;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx - headRx - earW * 0.12, headCy + s * 0.01),
          width: earW,
          height: earH,
        ),
        Radius.circular(earW * 0.6),
      ),
      darkNavy,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx + headRx + earW * 0.12, headCy + s * 0.01),
          width: earW,
          height: earH,
        ),
        Radius.circular(earW * 0.6),
      ),
      darkNavy,
    );

    // 3. Soft rounded robot head
    final headRect = Rect.fromCenter(
      center: Offset(cx, headCy),
      width: headRx * 2,
      height: headRy * 2,
    );
    canvas.drawOval(headRect, headFill);

    // Subtle glossy rim highlight
    final glossPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.022
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      headRect.deflate(s * 0.035),
      math.pi * 1.08,
      math.pi * 0.32,
      false,
      glossPaint,
    );

    // 4. Dark navy visor screen
    final visorW = headRx * 1.44;
    final visorH = headRy * 1.08;
    final visorRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, headCy + s * 0.01),
        width: visorW,
        height: visorH,
      ),
      Radius.circular(visorH * 0.34),
    );
    canvas.drawRRect(visorRect, darkNavy);

    // 5. Expressive eyes & mouth inside visor
    final eyePaint = Paint()..color = Colors.white;
    final eyeStroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.036
      ..strokeCap = StrokeCap.round;

    final eyeOffsetX = visorW * 0.23;
    final eyeY = headCy - s * 0.015;
    final eyeR = s * 0.068;

    final lookShiftX = emotion == AiRobotEmotion.thinking
        ? math.sin(phase) * (s * 0.035)
        : 0.0;

    final leftCenter = Offset(cx - eyeOffsetX + lookShiftX, eyeY);
    final rightCenter = Offset(cx + eyeOffsetX + lookShiftX, eyeY);

    if (emotion == AiRobotEmotion.excited) {
      // Joyful curved ^ ^ eyes + subtle rosy cheeks
      _drawHappyArcEye(canvas, leftCenter, eyeR, eyeStroke);
      _drawHappyArcEye(canvas, rightCenter, eyeR, eyeStroke);
      final cheekPaint = Paint()
        ..color = const Color(0xFFFF7A90).withValues(alpha: 0.45);
      canvas.drawCircle(
        Offset(leftCenter.dx - eyeR * 0.55, eyeY + eyeR * 1.1),
        eyeR * 0.42,
        cheekPaint,
      );
      canvas.drawCircle(
        Offset(rightCenter.dx + eyeR * 0.55, eyeY + eyeR * 1.1),
        eyeR * 0.42,
        cheekPaint,
      );
    } else if (emotion == AiRobotEmotion.love) {
      // Expressive glowing coral heart eyes
      final heartPaint = Paint()..color = const Color(0xFFFF6B81);
      _drawHeartEye(canvas, leftCenter, eyeR * 1.12, heartPaint);
      _drawHeartEye(canvas, rightCenter, eyeR * 1.12, heartPaint);
    } else if (emotion == AiRobotEmotion.surprised) {
      // Wide curious O O eyes with bright pupils
      canvas.drawCircle(leftCenter, eyeR * 1.18, eyePaint);
      canvas.drawCircle(rightCenter, eyeR * 1.18, eyePaint);
      final pupil = Paint()..color = const Color(0xFF0F1D32);
      canvas.drawCircle(leftCenter, eyeR * 0.42, pupil);
      canvas.drawCircle(rightCenter, eyeR * 0.42, pupil);
    } else if (emotion == AiRobotEmotion.wink) {
      // Left open eye + right playful wink
      canvas.drawCircle(leftCenter, eyeR, eyePaint);
      _drawHappyArcEye(canvas, rightCenter, eyeR, eyeStroke);
    } else {
      // Round glowing eyes with smooth blink squash
      final scaleY = (1.0 - blinkProgress * 0.88).clamp(0.12, 1.0);
      canvas.drawOval(
        Rect.fromCenter(
          center: leftCenter,
          width: eyeR * 2,
          height: eyeR * 2 * scaleY,
        ),
        eyePaint,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: rightCenter,
          width: eyeR * 2,
          height: eyeR * 2 * scaleY,
        ),
        eyePaint,
      );
    }

    // Mouth expression
    final mouthY = headCy + visorH * 0.24;
    if (emotion == AiRobotEmotion.thinking ||
        emotion == AiRobotEmotion.surprised) {
      // Cute small curious 'o' mouth
      canvas.drawCircle(
        Offset(cx + lookShiftX * 0.6, mouthY + s * 0.01),
        emotion == AiRobotEmotion.surprised ? s * 0.036 : s * 0.026,
        eyePaint,
      );
    } else {
      // Warm D-shaped smile (wider when excited/love)
      final wide =
          emotion == AiRobotEmotion.excited || emotion == AiRobotEmotion.love;
      final smileW = wide ? s * 0.14 : s * 0.105;
      final smileH = wide ? s * 0.075 : s * 0.055;
      final mouthRect = Rect.fromCenter(
        center: Offset(cx, mouthY),
        width: smileW,
        height: smileH * 2,
      );
      canvas.drawArc(mouthRect, 0, math.pi, true, eyePaint);
    }

    // 6. Three coral-orange animated dots below (matching the robot icon)
    if (showThinkingDots) {
      final dotColor = Paint()..color = const Color(0xFFE05A3F);
      final dotR = s * 0.036;
      final dotSpacing = s * 0.115;
      final baseY = s * 1.04;
      for (int i = -1; i <= 1; i++) {
        final wave = emotion == AiRobotEmotion.thinking
            ? math.sin(phase * 2.0 - (i + 1) * 0.9) * (s * 0.035)
            : math.sin(phase - (i + 1) * 0.7) * (s * 0.012);
        canvas.drawCircle(
          Offset(cx + i * dotSpacing, baseY - wave.abs()),
          dotR,
          dotColor,
        );
      }
    }
  }

  void _drawHappyArcEye(
    Canvas canvas,
    Offset center,
    double r,
    Paint strokePaint,
  ) {
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy + r * 0.25),
        width: r * 1.9,
        height: r * 1.6,
      ),
      math.pi * 1.12,
      math.pi * 0.76,
      false,
      strokePaint,
    );
  }

  void _drawHeartEye(Canvas canvas, Offset center, double r, Paint paint) {
    final path = Path()
      ..moveTo(center.dx, center.dy + r * 0.72)
      ..cubicTo(
        center.dx - r * 1.15,
        center.dy + r * 0.05,
        center.dx - r * 0.95,
        center.dy - r * 0.95,
        center.dx,
        center.dy - r * 0.3,
      )
      ..cubicTo(
        center.dx + r * 0.95,
        center.dy - r * 0.95,
        center.dx + r * 1.15,
        center.dy + r * 0.05,
        center.dx,
        center.dy + r * 0.72,
      )
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _AiRobotPainter oldDelegate) {
    return oldDelegate.emotion != emotion ||
        oldDelegate.blinkProgress != blinkProgress ||
        oldDelegate.phase != phase ||
        oldDelegate.showThinkingDots != showThinkingDots;
  }
}
