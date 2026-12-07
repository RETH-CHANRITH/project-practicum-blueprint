import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// All 16 expressive faces supported by [GreetingAvatarOrb].
enum OrbExpression {
  neutral,
  attentive,
  surprised,
  excited,
  happy,
  laughing,
  angry,
  sad,
  scared,
  suspicious,
  confused,
  curious,
  proud,
  shy,
  unimpressed,
  sleepy,
}

/// Normalized geometry for an expressive pair of eyes inside a circular orb.
/// Offsets and sizes are fractions of the orb diameter.
@immutable
class OrbExpressionSpec {
  final Offset leftOffset;
  final Offset rightOffset;
  final Size leftSize;
  final Size rightSize;
  final double leftAngle;
  final double rightAngle;
  final double leftRadius;
  final double rightRadius;

  const OrbExpressionSpec({
    required this.leftOffset,
    required this.rightOffset,
    required this.leftSize,
    required this.rightSize,
    required this.leftAngle,
    required this.rightAngle,
    this.leftRadius = 0.5,
    this.rightRadius = 0.5,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OrbExpressionSpec &&
          runtimeType == other.runtimeType &&
          leftOffset == other.leftOffset &&
          rightOffset == other.rightOffset &&
          leftSize == other.leftSize &&
          rightSize == other.rightSize &&
          leftAngle == other.leftAngle &&
          rightAngle == other.rightAngle &&
          leftRadius == other.leftRadius &&
          rightRadius == other.rightRadius;

  @override
  int get hashCode => Object.hash(
    leftOffset,
    rightOffset,
    leftSize,
    rightSize,
    leftAngle,
    rightAngle,
    leftRadius,
    rightRadius,
  );

  /// Linearly interpolates between two [OrbExpressionSpec]s for smooth morphing.
  static OrbExpressionSpec lerp(
    OrbExpressionSpec a,
    OrbExpressionSpec b,
    double t,
  ) {
    return OrbExpressionSpec(
      leftOffset: Offset.lerp(a.leftOffset, b.leftOffset, t) ?? b.leftOffset,
      rightOffset:
          Offset.lerp(a.rightOffset, b.rightOffset, t) ?? b.rightOffset,
      leftSize: Size.lerp(a.leftSize, b.leftSize, t) ?? b.leftSize,
      rightSize: Size.lerp(a.rightSize, b.rightSize, t) ?? b.rightSize,
      leftAngle: lerpDouble(a.leftAngle, b.leftAngle, t) ?? b.leftAngle,
      rightAngle: lerpDouble(a.rightAngle, b.rightAngle, t) ?? b.rightAngle,
      leftRadius: lerpDouble(a.leftRadius, b.leftRadius, t) ?? b.leftRadius,
      rightRadius: lerpDouble(a.rightRadius, b.rightRadius, t) ?? b.rightRadius,
    );
  }

  /// Returns the distinct eye geometry for each [OrbExpression].
  static OrbExpressionSpec forExpression(OrbExpression expression) {
    return switch (expression) {
      // Slender pills slightly upper-right
      OrbExpression.neutral => const OrbExpressionSpec(
        leftOffset: Offset(-0.07, -0.14),
        rightOffset: Offset(0.16, -0.17),
        leftSize: Size(0.085, 0.16),
        rightSize: Size(0.085, 0.16),
        leftAngle: -0.20,
        rightAngle: -0.20,
      ),
      // Tall centered vertical pills
      OrbExpression.attentive => const OrbExpressionSpec(
        leftOffset: Offset(-0.11, -0.02),
        rightOffset: Offset(0.11, -0.02),
        leftSize: Size(0.085, 0.19),
        rightSize: Size(0.085, 0.19),
        leftAngle: 0.0,
        rightAngle: 0.0,
      ),
      // Large wide circles
      OrbExpression.surprised => const OrbExpressionSpec(
        leftOffset: Offset(-0.135, 0.02),
        rightOffset: Offset(0.135, 0.02),
        leftSize: Size(0.165, 0.165),
        rightSize: Size(0.165, 0.165),
        leftAngle: 0.0,
        rightAngle: 0.0,
      ),
      // Tall wide cheerful ovals slightly lower
      OrbExpression.excited => const OrbExpressionSpec(
        leftOffset: Offset(-0.13, 0.08),
        rightOffset: Offset(0.14, 0.06),
        leftSize: Size(0.145, 0.215),
        rightSize: Size(0.145, 0.215),
        leftAngle: -0.12,
        rightAngle: -0.12,
      ),
      // Horizontal soft pills upper-center
      OrbExpression.happy => const OrbExpressionSpec(
        leftOffset: Offset(-0.125, -0.09),
        rightOffset: Offset(0.125, -0.09),
        leftSize: Size(0.14, 0.08),
        rightSize: Size(0.14, 0.08),
        leftAngle: 0.0,
        rightAngle: 0.0,
      ),
      // Cheerfully angled thin squint pills
      OrbExpression.laughing => const OrbExpressionSpec(
        leftOffset: Offset(-0.13, -0.10),
        rightOffset: Offset(0.13, -0.10),
        leftSize: Size(0.145, 0.07),
        rightSize: Size(0.145, 0.07),
        leftAngle: 0.24,
        rightAngle: -0.24,
      ),
      // Inward-slanted furrowed pills
      OrbExpression.angry => const OrbExpressionSpec(
        leftOffset: Offset(-0.13, -0.08),
        rightOffset: Offset(0.13, -0.08),
        leftSize: Size(0.145, 0.075),
        rightSize: Size(0.145, 0.075),
        leftAngle: 0.36,
        rightAngle: -0.36,
      ),
      // Outward-drooping ovals
      OrbExpression.sad => const OrbExpressionSpec(
        leftOffset: Offset(-0.135, 0.06),
        rightOffset: Offset(0.135, 0.06),
        leftSize: Size(0.115, 0.18),
        rightSize: Size(0.115, 0.18),
        leftAngle: -0.30,
        rightAngle: 0.30,
      ),
      // Large tall vertical ovals lower-center
      OrbExpression.scared => const OrbExpressionSpec(
        leftOffset: Offset(-0.14, 0.12),
        rightOffset: Offset(0.14, 0.12),
        leftSize: Size(0.15, 0.245),
        rightSize: Size(0.15, 0.245),
        leftAngle: 0.0,
        rightAngle: 0.0,
        leftRadius: 0.44,
        rightRadius: 0.44,
      ),
      // Asymmetric tall left pill + small right dot
      OrbExpression.suspicious => const OrbExpressionSpec(
        leftOffset: Offset(-0.12, -0.05),
        rightOffset: Offset(0.15, -0.07),
        leftSize: Size(0.09, 0.175),
        rightSize: Size(0.08, 0.08),
        leftAngle: -0.06,
        rightAngle: 0.0,
      ),
      // Asymmetric tall left oval + slanted short right pill
      OrbExpression.confused => const OrbExpressionSpec(
        leftOffset: Offset(-0.13, -0.06),
        rightOffset: Offset(0.135, -0.02),
        leftSize: Size(0.11, 0.185),
        rightSize: Size(0.125, 0.075),
        leftAngle: -0.14,
        rightAngle: 0.34,
      ),
      // Head-tilted pair slightly down-right
      OrbExpression.curious => const OrbExpressionSpec(
        leftOffset: Offset(-0.08, 0.06),
        rightOffset: Offset(0.15, 0.03),
        leftSize: Size(0.105, 0.18),
        rightSize: Size(0.105, 0.18),
        leftAngle: -0.18,
        rightAngle: -0.18,
      ),
      // Calm outward-tilted upper pills
      OrbExpression.proud => const OrbExpressionSpec(
        leftOffset: Offset(-0.13, -0.09),
        rightOffset: Offset(0.13, -0.09),
        leftSize: Size(0.135, 0.075),
        rightSize: Size(0.135, 0.075),
        leftAngle: -0.12,
        rightAngle: 0.12,
      ),
      // Smaller modest ovals tucked lower-left
      OrbExpression.shy => const OrbExpressionSpec(
        leftOffset: Offset(-0.16, 0.12),
        rightOffset: Offset(0.06, 0.14),
        leftSize: Size(0.085, 0.145),
        rightSize: Size(0.085, 0.145),
        leftAngle: 0.08,
        rightAngle: 0.08,
      ),
      // Thin flat deadpan bars
      OrbExpression.unimpressed => const OrbExpressionSpec(
        leftOffset: Offset(-0.13, -0.02),
        rightOffset: Offset(0.13, -0.02),
        leftSize: Size(0.14, 0.055),
        rightSize: Size(0.14, 0.055),
        leftAngle: 0.0,
        rightAngle: 0.0,
        leftRadius: 0.45,
        rightRadius: 0.45,
      ),
      // Low calm half-closed ovals slightly lower-right
      OrbExpression.sleepy => const OrbExpressionSpec(
        leftOffset: Offset(-0.08, 0.10),
        rightOffset: Offset(0.14, 0.09),
        leftSize: Size(0.105, 0.085),
        rightSize: Size(0.105, 0.085),
        leftAngle: 0.06,
        rightAngle: 0.06,
      ),
    };
  }
}

/// Paints a smoothly morphed, blinking, and gazing pair of crisp white eyes.
class OrbEyesPainter extends CustomPainter {
  final OrbExpressionSpec spec;
  final Offset gazeOffset;
  final double blinkScaleY;

  const OrbEyesPainter({
    required this.spec,
    required this.gazeOffset,
    required this.blinkScaleY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final diameter = size.shortestSide;
    final center = Offset(size.width / 2, size.height / 2) + gazeOffset;
    final paint = Paint()
      ..color = Colors.white
      ..isAntiAlias = true;

    _drawEye(
      canvas: canvas,
      paint: paint,
      eyeCenter: center + spec.leftOffset * diameter,
      eyeSize: spec.leftSize * diameter,
      angle: spec.leftAngle,
      radiusFraction: spec.leftRadius,
    );
    _drawEye(
      canvas: canvas,
      paint: paint,
      eyeCenter: center + spec.rightOffset * diameter,
      eyeSize: spec.rightSize * diameter,
      angle: spec.rightAngle,
      radiusFraction: spec.rightRadius,
    );
  }

  void _drawEye({
    required Canvas canvas,
    required Paint paint,
    required Offset eyeCenter,
    required Size eyeSize,
    required double angle,
    required double radiusFraction,
  }) {
    final cornerRadius = Radius.circular(
      eyeSize.shortestSide * radiusFraction,
    );
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: eyeSize.width,
      height: eyeSize.height,
    );

    canvas.save();
    canvas.translate(eyeCenter.dx, eyeCenter.dy);
    canvas.rotate(angle);
    canvas.scale(1.0, blinkScaleY);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, cornerRadius), paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant OrbEyesPainter oldDelegate) {
    return oldDelegate.spec != spec ||
        oldDelegate.gazeOffset != gazeOffset ||
        oldDelegate.blinkScaleY != blinkScaleY;
  }
}
