import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Builds a rounded rectangle path with a smooth concave bottom-right cutout
/// notch so a protruding action pill (like `Apply Now ↗`) nests seamlessly.
Path buildNotchedCardPath(
  Size size, {
  double cardRadius = 22.0,
  double notchWidth = 148.0,
  double notchHeight = 26.0,
  double notchRightMargin = 22.0,
  double outerFillet = 10.0,
  double innerFillet = 16.0,
}) {
  final w = size.width;
  final h = size.height;
  final r = math.min(cardRadius, math.min(w, h) / 2);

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
  path.lineTo(w - r, 0);
  path.quadraticBezierTo(w, 0, w, r);
  path.lineTo(w, h - r);
  path.quadraticBezierTo(w, h, w - r, h);
  path.lineTo(safeRightX + rOut, h);
  path.quadraticBezierTo(safeRightX, h, safeRightX, h - rOut);
  path.lineTo(safeRightX, topY + rIn);
  path.quadraticBezierTo(safeRightX, topY, safeRightX - rIn, topY);
  path.lineTo(safeLeftX + rIn, topY);
  path.quadraticBezierTo(safeLeftX, topY, safeLeftX, topY + rIn);
  path.lineTo(safeLeftX, h - rOut);
  path.quadraticBezierTo(safeLeftX, h, safeLeftX - rOut, h);
  path.lineTo(r, h);
  path.quadraticBezierTo(0, h, 0, h - r);
  path.lineTo(0, r);
  path.quadraticBezierTo(0, 0, r, 0);
  path.close();

  return path;
}

/// Paints a crisp solid-white notched card with soft shadow and continuous
/// border stroke following the smooth concave bottom-right notch.
class NotchedCardSurface extends StatelessWidget {
  final Widget child;
  final Color color;
  final Color borderColor;
  final double cardRadius;
  final double notchWidth;
  final double notchHeight;
  final double notchRightMargin;

  const NotchedCardSurface({
    super.key,
    required this.child,
    this.color = Colors.white,
    this.borderColor = const Color(0xFFE9EFF7),
    this.cardRadius = 22.0,
    this.notchWidth = 148.0,
    this.notchHeight = 26.0,
    this.notchRightMargin = 22.0,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _NotchedCardPainter(
        color: color,
        borderColor: borderColor,
        cardRadius: cardRadius,
        notchWidth: notchWidth,
        notchHeight: notchHeight,
        notchRightMargin: notchRightMargin,
      ),
      child: child,
    );
  }
}

class _NotchedCardPainter extends CustomPainter {
  final Color color;
  final Color borderColor;
  final double cardRadius;
  final double notchWidth;
  final double notchHeight;
  final double notchRightMargin;

  _NotchedCardPainter({
    required this.color,
    required this.borderColor,
    required this.cardRadius,
    required this.notchWidth,
    required this.notchHeight,
    required this.notchRightMargin,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final path = buildNotchedCardPath(
      size,
      cardRadius: cardRadius,
      notchWidth: notchWidth,
      notchHeight: notchHeight,
      notchRightMargin: notchRightMargin,
    );

    // Ultra-clean soft ambient drop shadow (no muddy smudge inside the notch)
    canvas.drawPath(
      path.shift(const Offset(0, 5)),
      Paint()
        ..color = const Color(0xFF0F172A).withValues(alpha: 0.055)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );

    // Solid white surface
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );

    // Continuous crisp hairline border along the notched contour
    canvas.drawPath(
      path,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(covariant _NotchedCardPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.cardRadius != cardRadius ||
        oldDelegate.notchWidth != notchWidth ||
        oldDelegate.notchHeight != notchHeight ||
        oldDelegate.notchRightMargin != notchRightMargin;
  }
}
