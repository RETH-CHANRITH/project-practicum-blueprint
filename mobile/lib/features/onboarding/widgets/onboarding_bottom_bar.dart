import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// Soft cool-gray bottom tray with a clearly visible centered S-curve dome
/// rising smoothly above the jade-mint CTA pill ("Get Started" -> "Next" -> "Next").
class OnboardingBottomBar extends StatefulWidget {
  final String primaryLabel;
  final VoidCallback onPrimaryAction;

  const OnboardingBottomBar({
    super.key,
    required this.primaryLabel,
    required this.onPrimaryAction,
  });

  @override
  State<OnboardingBottomBar> createState() => _OnboardingBottomBarState();
}

class _OnboardingBottomBarState extends State<OnboardingBottomBar> {
  bool _ctaPressed = false;

  static const Color _trayColor = Color(0xFFDCE3F0);
  static const Color _trayBottomColor = Color(0xFFE7ECF6);
  static const Color _mintTop = Color(0xFF43C99F);
  static const Color _mintBottom = Color(0xFF35B78E);

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return SizedBox(
      height: 166 + bottomInset,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          // Clearly visible bold S-curve center-dome footer completely above CTA pill.
          const Positioned.fill(
            child: CustomPaint(
              painter: _CenterDomeTrayPainter(
                topColor: _trayColor,
                bottomColor: _trayBottomColor,
              ),
            ),
          ),

          // Jade-mint pill CTA sitting cleanly inside the tray below the curve.
          Positioned(
            top: 64,
            child: AnimatedScale(
              scale: _ctaPressed ? 0.96 : 1.0,
              duration: const Duration(milliseconds: 110),
              curve: Curves.easeOut,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [_mintTop, _mintBottom],
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x4A3EC198),
                      blurRadius: 22,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(28),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      widget.onPrimaryAction();
                    },
                    onHighlightChanged: (v) {
                      if (_ctaPressed != v) setState(() => _ctaPressed = v);
                    },
                    child: SizedBox(
                      width: 186,
                      height: 50,
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          switchInCurve: Curves.easeOut,
                          switchOutCurve: Curves.easeIn,
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: ScaleTransition(
                              scale: Tween<double>(begin: 0.92, end: 1.0)
                                  .animate(anim),
                              child: child,
                            ),
                          ),
                          child: Text(
                            widget.primaryLabel,
                            key: ValueKey(widget.primaryLabel),
                            style: GoogleFonts.inter(
                              color: Colors.white,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.25,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Draws flat shoulders (`y = 54`) rising via a smooth, prominent S-curve dome
/// to `y = 4` (`50px` crest height) cleanly above the Mint CTA pill (`top = 64`).
class _CenterDomeTrayPainter extends CustomPainter {
  final Color topColor;
  final Color bottomColor;

  const _CenterDomeTrayPainter({
    required this.topColor,
    required this.bottomColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final midX = w / 2;

    const double baseY = 54.0;
    const double peakY = 4.0;
    final double halfSpan = (w * 0.35).clamp(118.0, 158.0);

    final path = Path()
      ..moveTo(0, baseY)
      ..lineTo(midX - halfSpan, baseY)
      ..cubicTo(
        midX - halfSpan * 0.50,
        baseY,
        midX - halfSpan * 0.44,
        peakY,
        midX,
        peakY,
      )
      ..cubicTo(
        midX + halfSpan * 0.44,
        peakY,
        midX + halfSpan * 0.50,
        baseY,
        midX + halfSpan,
        baseY,
      )
      ..lineTo(w, baseY)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    final rect = Rect.fromLTWH(0, 0, w, h);
    final gradientPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [topColor, bottomColor],
      ).createShader(rect);

    canvas.drawPath(path, gradientPaint);
  }

  @override
  bool shouldRepaint(covariant _CenterDomeTrayPainter oldDelegate) =>
      oldDelegate.topColor != topColor ||
      oldDelegate.bottomColor != bottomColor;
}
