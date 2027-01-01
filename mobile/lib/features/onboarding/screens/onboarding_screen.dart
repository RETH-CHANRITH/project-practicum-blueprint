import 'package:flutter/material.dart';

import '../../../app/app_router.dart';
import '../models/onboarding_slide.dart';
import '../widgets/onboarding_animated_text.dart';
import '../widgets/onboarding_bottom_bar.dart';
import '../widgets/onboarding_illustration.dart';
import '../widgets/onboarding_indicator.dart';
import '../widgets/onboarding_skip_button.dart';

/// SCR-01 (Welcome / Onboarding): Dynamic, 120fps swipe-animated 3-slide flow.
/// Kept strictly modular under `features/onboarding/`.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  bool _precached = false;

  static const Color _titleInk = Color(0xFF161D2B);
  static const Color _subtitleMuted = Color(0xFF64748B);

  List<OnboardingSlide> get _slides => OnboardingSlide.slides;
  bool get _isLastPage => _currentPage == _slides.length - 1;
  String get _primaryLabel => _currentPage == 0 ? 'Get Started' : 'Next';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      for (final slide in _slides) {
        precacheImage(AssetImage(slide.assetPath), context);
      }
    }
  }

  double get _currentOffset {
    if (_pageController.hasClients && _pageController.position.haveDimensions) {
      return _pageController.page ?? _currentPage.toDouble();
    }
    return _currentPage.toDouble();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _handleAdvance() {
    if (_isLastPage) {
      Navigator.pushReplacementNamed(context, AppRouter.authWelcome);
    } else {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 390),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  void _jumpToPage(int index) {
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeInOutCubic,
    );
  }

  void _handleSkip() {
    Navigator.pushReplacementNamed(context, AppRouter.authWelcome);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Top-right Skip pill button.
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OnboardingSkipButton(onPressed: _handleSkip),
                ],
              ),
            ),

            // Dynamic swipeable carousel animated at full refresh rate without
            // rebuilding unrelated parent widgets.
            Expanded(
              child: AnimatedBuilder(
                animation: _pageController,
                builder: (context, _) {
                  final offset = _currentOffset;
                  return Column(
                    children: [
                      Expanded(
                        child: PageView.builder(
                          controller: _pageController,
                          physics: const BouncingScrollPhysics(),
                          itemCount: _slides.length,
                          onPageChanged: (index) {
                            if (_currentPage != index) {
                              setState(() => _currentPage = index);
                            }
                          },
                          itemBuilder: (context, index) {
                            final slide = _slides[index];
                            final signedDelta =
                                (index - offset).clamp(-1.0, 1.0);
                            final delta = signedDelta.abs();
                            final curvedDelta =
                                Curves.easeOutCubic.transform(delta);
                            final opacity =
                                (1.0 - curvedDelta * 0.88).clamp(0.0, 1.0);
                            final scale = 1.0 - (curvedDelta * 0.11);
                            final shiftY = curvedDelta * 14.0;
                            final parallaxX = signedDelta * 32.0;

                            return Padding(
                              padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
                              child: Opacity(
                                opacity: opacity,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Transform.translate(
                                        offset: Offset(parallaxX * 0.45, shiftY),
                                        child: Transform.scale(
                                          scale: scale,
                                          child: OnboardingIllustration(
                                            assetPath: slide.assetPath,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    Transform.translate(
                                      offset: Offset(parallaxX, shiftY * 0.45),
                                      child: OnboardingAnimatedText(
                                        tag: slide.tag,
                                        titlePrefix: slide.titlePrefix,
                                        titleAccent: slide.titleAccent,
                                        description: slide.description,
                                        isActive: index == _currentPage,
                                        titleColor: _titleInk,
                                        subtitleColor: _subtitleMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      OnboardingIndicator(
                        count: _slides.length,
                        pageOffset: offset,
                        onDotTap: _jumpToPage,
                      ),
                      const SizedBox(height: 18),
                    ],
                  );
                },
              ),
            ),

            // Dynamic transition-synced water-wave footer + stationary CTA pill.
            OnboardingBottomBar(
              primaryLabel: _primaryLabel,
              onPrimaryAction: _handleAdvance,
              pageController: _pageController,
              currentPage: _currentPage,
            ),
          ],
        ),
      ),
    );
  }
}
