import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Smooth fractional page indicator that stretches and color-interpolates
/// dynamically as the user swipes between slides, and supports tap-to-jump.
class OnboardingIndicator extends StatelessWidget {
  final int count;
  final double pageOffset;
  final ValueChanged<int>? onDotTap;

  const OnboardingIndicator({
    super.key,
    required this.count,
    required this.pageOffset,
    this.onDotTap,
  });

  static const Color _mintActive = Color(0xFF3EC198);
  static const Color _mintInactive = Color(0xFFD2EFE6);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (index) {
        final distance = (pageOffset - index).abs().clamp(0.0, 1.0);
        final progress = 1.0 - distance;
        final width = lerpDouble(6.0, 16.0, progress)!;
        final color = Color.lerp(_mintInactive, _mintActive, progress)!;

        return GestureDetector(
          onTap: onDotTap != null ? () => onDotTap!(index) : null,
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3.5, vertical: 6),
            child: Container(
              width: width,
              height: 6,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
        );
      }),
    );
  }
}
