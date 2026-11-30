import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Displays an onboarding illustration asset wrapped in a RepaintBoundary
/// with a gentle floating effect so surrounding widgets never repaint.
class OnboardingIllustration extends StatefulWidget {
  final String assetPath;

  const OnboardingIllustration({
    super.key,
    required this.assetPath,
  });

  @override
  State<OnboardingIllustration> createState() => _OnboardingIllustrationState();
}

class _OnboardingIllustrationState extends State<OnboardingIllustration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _floatController;

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _floatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 380,
          maxHeight: 350,
        ),
        child: AnimatedBuilder(
          animation: _floatController,
          builder: (context, child) {
            final dy = math.sin(_floatController.value * 2 * math.pi) * 4.0;
            return Transform.translate(
              offset: Offset(0, dy),
              child: child,
            );
          },
          child: Image.asset(
            widget.assetPath,
            width: double.infinity,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
          ),
        ),
      ),
    );
  }
}
