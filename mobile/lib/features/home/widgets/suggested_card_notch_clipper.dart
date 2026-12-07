import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Builds a rounded rectangle path with a smooth concave bottom-right cutout
/// notch so the floating `View Job` pill nests cleanly into the card edge.
Path buildSuggestedNotchedCardPath(
  Size size, {
  double cardRadius = 24.0,
  double notchWidth = 142.0,
  double notchHeight = 24.0,
  double notchRightMargin = 34.0,
  double outerFillet = 10.0,
  double innerFillet = 16.0,
}) {
  final w = size.width;
  final h = size.height;
  final r = math.min(cardRadius, math.min(w, h) / 2);

  // Ensure the right shoulder of the notch never collides with the bottom-right radius.
  final safeRightX = math.min(w - notchRightMargin, w - r - outerFillet);
  final safeLeftX = math.max(r + outerFillet, safeRightX - notchWidth);
  final effectiveNotchW = safeRightX - safeLeftX;

  final path = Path();
  if (effectiveNotchW < innerFillet * 2 + 8 || notchHeight <= 0) {
    path.addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(r)));
    return path;
  }

  final topY = h - notchHeight;
  final rOut = math.min(outerFillet, notchHeight / 2);
  final rIn = math.min(innerFillet, notchHeight - rOut);

  path.moveTo(r, 0);
  // Top edge & top-right corner
  path.lineTo(w - r, 0);
  path.quadraticBezierTo(w, 0, w, r);
  // Right edge & bottom-right corner
  path.lineTo(w, h - r);
  path.quadraticBezierTo(w, h, w - r, h);
  // Bottom edge into right shoulder of concave notch
  path.lineTo(safeRightX + rOut, h);
  path.quadraticBezierTo(safeRightX, h, safeRightX, h - rOut);
  // Right wall up into inner top-right corner of notch
  path.lineTo(safeRightX, topY + rIn);
  path.quadraticBezierTo(safeRightX, topY, safeRightX - rIn, topY);
  // Top flat ceiling of notch to inner top-left corner
  path.lineTo(safeLeftX + rIn, topY);
  path.quadraticBezierTo(safeLeftX, topY, safeLeftX, topY + rIn);
  // Left wall down into left shoulder of concave notch
  path.lineTo(safeLeftX, h - rOut);
  path.quadraticBezierTo(safeLeftX, h, safeLeftX - rOut, h);
  // Remaining bottom edge & bottom-left corner
  path.lineTo(r, h);
  path.quadraticBezierTo(0, h, 0, h - r);
  // Left edge & top-left corner
  path.lineTo(0, r);
  path.quadraticBezierTo(0, 0, r, 0);
  path.close();

  return path;
}

/// Clips the Suggested Jobs card to the smooth concave bottom-right notch.
class SuggestedCardNotchClipper extends CustomClipper<Path> {
  final double cardRadius;
  final double notchWidth;
  final double notchHeight;
  final double notchRightMargin;
  final double outerFillet;
  final double innerFillet;

  const SuggestedCardNotchClipper({
    this.cardRadius = 24.0,
    this.notchWidth = 142.0,
    this.notchHeight = 24.0,
    this.notchRightMargin = 34.0,
    this.outerFillet = 10.0,
    this.innerFillet = 16.0,
  });

  @override
  Path getClip(Size size) => buildSuggestedNotchedCardPath(
        size,
        cardRadius: cardRadius,
        notchWidth: notchWidth,
        notchHeight: notchHeight,
        notchRightMargin: notchRightMargin,
        outerFillet: outerFillet,
        innerFillet: innerFillet,
      );

  @override
  bool shouldReclip(covariant SuggestedCardNotchClipper oldClipper) {
    return oldClipper.cardRadius != cardRadius ||
        oldClipper.notchWidth != notchWidth ||
        oldClipper.notchHeight != notchHeight ||
        oldClipper.notchRightMargin != notchRightMargin ||
        oldClipper.outerFillet != outerFillet ||
        oldClipper.innerFillet != innerFillet;
  }
}

/// Draws a soft drop shadow following the exact notched card silhouette.
class SuggestedCardNotchShadowPainter extends CustomPainter {
  final Color shadowColor;
  final double blurSigma;
  final Offset offset;

  const SuggestedCardNotchShadowPainter({
    required this.shadowColor,
    this.blurSigma = 12.0,
    this.offset = const Offset(0, 8),
  });

  @override
  void paint(Canvas canvas, Size size) {
    final path = buildSuggestedNotchedCardPath(size).shift(offset);
    final paint = Paint()
      ..color = shadowColor
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blurSigma);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant SuggestedCardNotchShadowPainter oldDelegate) {
    return oldDelegate.shadowColor != shadowColor ||
        oldDelegate.blurSigma != blurSigma ||
        oldDelegate.offset != offset;
  }
}
