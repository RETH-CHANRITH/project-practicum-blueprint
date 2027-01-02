import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../profile/providers/preferences_provider.dart';
import 'orb_expressions.dart';

/// Cambodia (ICT, UTC+7) time-of-day periods used for adaptive greeting & orb mood.
enum CambodiaDayPeriod { morning, afternoon, evening, night }

/// Expressive glowing teal/mint orb avatar that smoothly morphs across all 16
/// animated eye expressions, breathes, blinks, gently glances around, adapts
/// its palette to Cambodia time, and advances playfully on tap.
class GreetingAvatarOrb extends StatefulWidget {
  final CambodiaDayPeriod period;
  final double size;
  final bool isTrackingSearch;
  final double searchTrackProgress;

  const GreetingAvatarOrb({
    super.key,
    required this.period,
    this.size = 46,
    this.isTrackingSearch = false,
    this.searchTrackProgress = 0.0,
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
  bool _tickersEnabled = true;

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickersEnabled = TickerMode.valuesOf(context).enabled;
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
      if (!mounted || !_tickersEnabled) return;
      _blinkController.forward(from: 0.0);
    });
  }

  void _scheduleCycleTimer() {
    _cycleTimer?.cancel();
    _cycleTimer = Timer.periodic(const Duration(milliseconds: 3600), (_) {
      if (!mounted || !_tickersEnabled) return;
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

  ({Color highlight, Color mid, Color deep, Color glow}) _paletteFor(
    BuildContext context,
    CambodiaDayPeriod period,
  ) {
    Color accent;
    Color light;
    Color deep;
    try {
      final opt = context.watch<PreferencesProvider>().accentOption;
      accent = opt.color;
      light = opt.lightColor;
      deep = opt.deepColor;
    } catch (_) {
      accent = Theme.of(context).colorScheme.primary;
      light = Color.lerp(accent, Colors.white, 0.24)!;
      deep = Color.lerp(accent, Colors.black, 0.28)!;
    }

    return switch (period) {
      CambodiaDayPeriod.morning || CambodiaDayPeriod.afternoon => (
          highlight: Color.lerp(light, Colors.white, 0.18)!,
          mid: accent,
          deep: Color.lerp(accent, deep, 0.35)!,
          glow: light,
        ),
      CambodiaDayPeriod.evening => (
          highlight: light,
          mid: accent,
          deep: Color.lerp(accent, deep, 0.65)!,
          glow: accent,
        ),
      CambodiaDayPeriod.night => (
          highlight: Color.lerp(light, accent, 0.35)!,
          mid: Color.lerp(accent, deep, 0.30)!,
          deep: deep,
          glow: accent,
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
    final palette = _paletteFor(context, widget.period);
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
          final idleGazeX = math.sin(gazeAngle) * (size * 0.038);
          final idleGazeY = math.sin(gazeAngle * 2.0) * (size * 0.018);
          final blinkT =
              _blinkController.isAnimating ? _blinkController.value : 0.0;
          final idleBlinkY = _blinkScale(blinkT);
          final idleSpec = _currentMorphedSpec();

          return TweenAnimationBuilder<double>(
            tween: Tween<double>(end: widget.isTrackingSearch ? 1.0 : 0.0),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            builder: (context, trackActive, _) {
              return TweenAnimationBuilder<double>(
                tween: Tween<double>(
                  end: widget.searchTrackProgress.clamp(0.0, 1.0),
                ),
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                builder: (context, trackT, _) {
                  // Smoothly blend idle gaze -> active downward & rightward tracking
                  final targetGazeX = (-0.02 + 0.24 * trackT) * size;
                  final targetGazeY = size * 0.14;
                  final gazeX =
                      idleGazeX + (targetGazeX - idleGazeX) * trackActive;
                  final gazeY =
                      idleGazeY + (targetGazeY - idleGazeY) * trackActive;
                  final blinkY = idleBlinkY + (1.0 - idleBlinkY) * trackActive;
                  final currentSpec = trackActive > 0.05
                      ? OrbExpressionSpec.lerp(
                          idleSpec,
                          OrbExpressionSpec.forExpression(
                            OrbExpression.attentive,
                          ),
                          trackActive,
                        )
                      : idleSpec;

                  // Smooth head lean, tilt & 3D yaw following the user's typing
                  final headDx = (1.5 + 4.5 * trackT) * trackActive;
                  final headDy = 2.8 * trackActive;
                  final headTiltZ = (0.04 - 0.26 * trackT) * trackActive;
                  final headYawY = (-0.08 - 0.28 * trackT) * trackActive;
                  final headPitchX = 0.16 * trackActive;

                  final headMatrix = Matrix4.identity()
                    ..setEntry(3, 2, 0.004)
                    ..rotateX(headPitchX)
                    ..rotateY(headYawY)
                    ..rotateZ(headTiltZ);

                  return Transform.translate(
                    offset: Offset(headDx, headDy),
                    child: Transform(
                      alignment: Alignment.center,
                      transform: headMatrix,
                      child: Transform.scale(
                        scale: orbScale * (1.0 + 0.04 * trackActive),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.easeOutCubic,
                          width: size,
                          height: size,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              center: const Alignment(-0.35, -0.40),
                              radius: 0.95,
                              colors: [
                                palette.highlight,
                                palette.mid,
                                palette.deep,
                              ],
                              stops: const [0.0, 0.56, 1.0],
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(
                                alpha: 0.42 + 0.24 * trackActive,
                              ),
                              width: 1.25 + 0.3 * trackActive,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: palette.glow.withValues(
                                  alpha: 0.30 +
                                      0.16 * breath +
                                      0.18 * trackActive,
                                ),
                                blurRadius: 13 + 5 * breath + 6 * trackActive,
                                spreadRadius:
                                    0.4 + 1.1 * breath + 0.8 * trackActive,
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
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}
