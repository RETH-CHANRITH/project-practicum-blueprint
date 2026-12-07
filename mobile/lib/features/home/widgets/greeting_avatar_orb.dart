import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'orb_expressions.dart';

/// Cambodia (ICT, UTC+7) time-of-day periods used for adaptive greeting & orb mood.
enum CambodiaDayPeriod { morning, afternoon, evening, night }

/// Expressive glowing teal/mint orb avatar that smoothly morphs across all 16
/// animated eye expressions, breathes, blinks, gently glances around, adapts
/// its palette to Cambodia time, and advances playfully on tap.
class GreetingAvatarOrb extends StatefulWidget {
  final CambodiaDayPeriod period;
  final double size;

  const GreetingAvatarOrb({
    super.key,
    required this.period,
    this.size = 46,
  });

  @override
  State<GreetingAvatarOrb> createState() => _GreetingAvatarOrbState();
}

class _GreetingAvatarOrbState extends State<GreetingAvatarOrb>
    with TickerProviderStateMixin {
  late final AnimationController _breathController;
  late final AnimationController _gazeController;
  late final AnimationController _blinkController;
  late final AnimationController _tapController;
  late final AnimationController _expressionController;

  late int _expressionIndex;
  late OrbExpressionSpec _fromSpec;
  late OrbExpressionSpec _toSpec;

  Timer? _blinkTimer;
  Timer? _cycleTimer;

  @override
  void initState() {
    super.initState();

    _breathController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat(reverse: true);

    _gazeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4800),
    )..repeat();

    _blinkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );

    _tapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );

    _expressionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
      value: 1.0,
    );

    final initialExpression = _initialExpressionFor(widget.period);
    _expressionIndex = OrbExpression.values.indexOf(initialExpression);
    _fromSpec = OrbExpressionSpec.forExpression(initialExpression);
    _toSpec = _fromSpec;

    _scheduleBlinkTimer();
    _scheduleCycleTimer();
  }

  OrbExpression _initialExpressionFor(CambodiaDayPeriod period) {
    return switch (period) {
      CambodiaDayPeriod.morning => OrbExpression.happy,
      CambodiaDayPeriod.afternoon => OrbExpression.attentive,
      CambodiaDayPeriod.evening => OrbExpression.proud,
      CambodiaDayPeriod.night => OrbExpression.sleepy,
    };
  }

  @override
  void didUpdateWidget(covariant GreetingAvatarOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.period != widget.period) {
      _scheduleBlinkTimer();
    }
  }

  void _scheduleBlinkTimer() {
    _blinkTimer?.cancel();
    final intervalMs = switch (widget.period) {
      CambodiaDayPeriod.morning => 3400,
      CambodiaDayPeriod.afternoon => 3800,
      CambodiaDayPeriod.evening => 4100,
      CambodiaDayPeriod.night => 4600,
    };
    _blinkTimer = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
      if (!mounted) return;
      _blinkController.forward(from: 0.0);
    });
  }

  void _scheduleCycleTimer() {
    _cycleTimer?.cancel();
    _cycleTimer = Timer.periodic(const Duration(milliseconds: 3600), (_) {
      if (!mounted) return;
      _advanceExpression();
    });
  }

  OrbExpressionSpec _currentMorphedSpec() {
    final t = Curves.easeInOutCubic.transform(_expressionController.value);
    return OrbExpressionSpec.lerp(_fromSpec, _toSpec, t);
  }

  void _advanceExpression() {
    _fromSpec = _currentMorphedSpec();
    _expressionIndex = (_expressionIndex + 1) % OrbExpression.values.length;
    _toSpec = OrbExpressionSpec.forExpression(
      OrbExpression.values[_expressionIndex],
    );
    _expressionController.forward(from: 0.0);
  }

  void _handleTap() {
    if (!mounted) return;
    HapticFeedback.selectionClick();
    _tapController.forward(from: 0.0);
    _advanceExpression();
    _scheduleCycleTimer();
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _cycleTimer?.cancel();
    _breathController.dispose();
    _gazeController.dispose();
    _blinkController.dispose();
    _tapController.dispose();
    _expressionController.dispose();
    super.dispose();
  }

  ({Color top, Color bottom, Color glow}) _paletteFor(
    CambodiaDayPeriod period,
  ) {
    return switch (period) {
      CambodiaDayPeriod.morning || CambodiaDayPeriod.afternoon => (
          top: const Color(0xFF43D4A0),
          bottom: const Color(0xFF24B88B),
          glow: const Color(0xFF34C998),
        ),
      CambodiaDayPeriod.evening => (
          top: const Color(0xFF2EC4A6),
          bottom: const Color(0xFF169E85),
          glow: const Color(0xFF23B197),
        ),
      CambodiaDayPeriod.night => (
          top: const Color(0xFF2AB59E),
          bottom: const Color(0xFF147D88),
          glow: const Color(0xFF1E9B95),
        ),
    };
  }

  double _blinkScale(double t) {
    // Smooth curve 1.0 -> 0.12 -> 1.0 across t in [0, 1].
    final closedAmount = math.sin(t * math.pi);
    return 1.0 - (0.88 * closedAmount);
  }

  double _tapBounceScale(double t) {
    if (t <= 0.0 || t >= 1.0) return 1.0;
    // Playful damped spring bounce.
    return 1.0 + math.sin(t * math.pi * 2.0) * (1.0 - t) * 0.14;
  }

  @override
  Widget build(BuildContext context) {
    final palette = _paletteFor(widget.period);
    final size = widget.size;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _handleTap,
      child: AnimatedBuilder(
        animation: Listenable.merge([
          _breathController,
          _gazeController,
          _blinkController,
          _tapController,
          _expressionController,
        ]),
        builder: (context, _) {
          final breath = Curves.easeInOut.transform(_breathController.value);
          final orbScale =
              (0.975 + 0.05 * breath) * _tapBounceScale(_tapController.value);

          // Smooth subtle gaze drift layered on top of each expression.
          final gazeAngle = _gazeController.value * math.pi * 2.0;
          final gazeX = math.sin(gazeAngle) * (size * 0.038);
          final gazeY = math.sin(gazeAngle * 2.0) * (size * 0.018);

          final blinkT =
              _blinkController.isAnimating ? _blinkController.value : 0.0;
          final blinkY = _blinkScale(blinkT);
          final currentSpec = _currentMorphedSpec();

          return Transform.scale(
            scale: orbScale,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeInOut,
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [palette.top, palette.bottom],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.45),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: palette.glow.withValues(alpha: 0.28 + 0.14 * breath),
                    blurRadius: 12 + 4 * breath,
                    spreadRadius: 0.5 + 1.0 * breath,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: SizedBox.expand(
                child: CustomPaint(
                  painter: OrbEyesPainter(
                    spec: currentSpec,
                    gazeOffset: Offset(gazeX, gazeY),
                    blinkScaleY: blinkY,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
