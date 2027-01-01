import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'onboarding_water_wave_painter.dart';

/// Dynamic single-wave S-curve ("ទឹករលក") bottom tray synced with slide
/// transitions, paired with a completely stationary jade-mint CTA pill
/// ("Get Started" -> "Next" -> "Next").
class OnboardingBottomBar extends StatefulWidget {
  final String primaryLabel;
  final VoidCallback onPrimaryAction;
  final PageController? pageController;
  final int currentPage;

  const OnboardingBottomBar({
    super.key,
    required this.primaryLabel,
    required this.onPrimaryAction,
    this.pageController,
    this.currentPage = 0,
  });

  @override
  State<OnboardingBottomBar> createState() => _OnboardingBottomBarState();
}

class _OnboardingBottomBarState extends State<OnboardingBottomBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveController;
  bool _ctaPressed = false;

  static const Color _mintTop = Color(0xFF43C99F);
  static const Color _mintBottom = Color(0xFF35B78E);

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3800),
    )..repeat();
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return SizedBox(
      height: 166 + bottomInset,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          // Smooth flowing & transition-reactive S-curve water wave ("ទឹករលក").
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: OnboardingWaterWavePainter(
                  animation: _waveController,
                  pageController: widget.pageController,
                  fallbackPage: widget.currentPage.toDouble(),
                ),
              ),
            ),
          ),

          // Stationary jade-mint pill CTA anchored cleanly in the center.
          Positioned(
            top: 66,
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
