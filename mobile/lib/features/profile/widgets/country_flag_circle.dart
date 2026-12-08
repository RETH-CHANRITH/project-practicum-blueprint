import 'package:flutter/material.dart';

/// Crisp high-DPI circular vector flag badge for Cambodia ('km') and
/// English / United Kingdom ('en') — renders identically across Android & iOS
/// without relying on inconsistent emoji fonts.
class CountryFlagCircle extends StatelessWidget {
  final String languageCode; // 'en' or 'km'
  final double size;

  const CountryFlagCircle({
    super.key,
    required this.languageCode,
    this.size = 36,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.16)
              : Colors.black.withValues(alpha: 0.08),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipOval(
        child: CustomPaint(
          size: Size.square(size),
          painter: languageCode == 'km'
              ? _CambodiaFlagPainter()
              : _UkFlagPainter(),
        ),
      ),
    );
  }
}

class _CambodiaFlagPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final blue = Paint()..color = const Color(0xFF032EA1);
    final red = Paint()..color = const Color(0xFFE00025);
    final white = Paint()
      ..color = Colors.white
      ..isAntiAlias = true;

    // Classic 1:2:1 horizontal bands (blue / red / blue)
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h * 0.26), blue);
    canvas.drawRect(Rect.fromLTWH(0, h * 0.26, w, h * 0.48), red);
    canvas.drawRect(Rect.fromLTWH(0, h * 0.74, w, h * 0.26), blue);

    // Clean stylized 3-tower Angkor Wat silhouette centered in the red band
    final cx = w * 0.50;
    final baseY = h * 0.65;

    // Base platform
    canvas.drawRect(
      Rect.fromLTRB(cx - w * 0.24, baseY - h * 0.06, cx + w * 0.24, baseY),
      white,
    );
    // Mid gallery
    canvas.drawRect(
      Rect.fromLTRB(
        cx - w * 0.19,
        baseY - h * 0.13,
        cx + w * 0.19,
        baseY - h * 0.06,
      ),
      white,
    );

    // Center spire (tallest)
    final centerTower = Path()
      ..moveTo(cx - w * 0.055, baseY - h * 0.13)
      ..lineTo(cx, baseY - h * 0.30)
      ..lineTo(cx + w * 0.055, baseY - h * 0.13)
      ..close();
    canvas.drawPath(centerTower, white);

    // Left spire
    final leftTower = Path()
      ..moveTo(cx - w * 0.16, baseY - h * 0.13)
      ..lineTo(cx - w * 0.115, baseY - h * 0.24)
      ..lineTo(cx - w * 0.07, baseY - h * 0.13)
      ..close();
    canvas.drawPath(leftTower, white);

    // Right spire
    final rightTower = Path()
      ..moveTo(cx + w * 0.07, baseY - h * 0.13)
      ..lineTo(cx + w * 0.115, baseY - h * 0.24)
      ..lineTo(cx + w * 0.16, baseY - h * 0.13)
      ..close();
    canvas.drawPath(rightTower, white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _UkFlagPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final navy = Paint()..color = const Color(0xFF012169);
    final whiteStroke = Paint()
      ..color = Colors.white
      ..strokeWidth = w * 0.18
      ..isAntiAlias = true;
    final redDiag = Paint()
      ..color = const Color(0xFFC8102E)
      ..strokeWidth = w * 0.075
      ..isAntiAlias = true;
    final whiteCross = Paint()..color = Colors.white;
    final redCross = Paint()..color = const Color(0xFFC8102E);

    // Navy background
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), navy);

    // Diagonal white saltire
    canvas.drawLine(Offset.zero, Offset(w, h), whiteStroke);
    canvas.drawLine(Offset(w, 0), Offset(0, h), whiteStroke);

    // Diagonal red saltire
    canvas.drawLine(Offset.zero, Offset(w, h), redDiag);
    canvas.drawLine(Offset(w, 0), Offset(0, h), redDiag);

    // White St George's cross border
    canvas.drawRect(Rect.fromLTWH(w * 0.36, 0, w * 0.28, h), whiteCross);
    canvas.drawRect(Rect.fromLTWH(0, h * 0.36, w, h * 0.28), whiteCross);

    // Red St George's cross
    canvas.drawRect(Rect.fromLTWH(w * 0.415, 0, w * 0.17, h), redCross);
    canvas.drawRect(Rect.fromLTWH(0, h * 0.415, w, h * 0.17), redCross);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
