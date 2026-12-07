import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';

/// Dynamic floating `←` arrow indicator that slides out from the left screen
/// edge and scales smoothly with the user's swipe-back progress.
class SwipeBackEdgeIndicator extends StatelessWidget {
  /// Normalized swipe progress in `[0.0, 1.0]`.
  final double progress;

  /// Vertical position where the user's finger is dragging.
  final double dragY;

  /// Whether the drag has crossed the pop-ready threshold.
  final bool isReadyToPop;

  const SwipeBackEdgeIndicator({
    super.key,
    required this.progress,
    required this.dragY,
    required this.isReadyToPop,
  });

  @override
  Widget build(BuildContext context) {
    if (progress <= 0.01) return const SizedBox.shrink();

    final clamped = progress.clamp(0.0, 1.0);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final topPos = (dragY - 22.0).clamp(96.0, screenHeight - 120.0);
    final translateX = -18.0 + (34.0 * Curves.easeOutCubic.transform(clamped));
    final scale = 0.72 + (0.28 * Curves.easeOutCubic.transform(clamped));

    return Positioned(
      left: translateX,
      top: topPos,
      child: IgnorePointer(
        child: Opacity(
          opacity: (clamped * 2.2).clamp(0.0, 1.0),
          child: Transform.scale(
            scale: scale,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isReadyToPop ? AppColors.primary : AppColors.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isReadyToPop
                      ? Colors.white.withValues(alpha: 0.9)
                      : const Color(0xFFE2EBF6),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (isReadyToPop
                            ? AppColors.primary
                            : const Color(0xFF0F172A))
                        .withValues(alpha: isReadyToPop ? 0.32 : 0.12),
                    blurRadius: 16,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: isReadyToPop ? Colors.white : AppColors.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
