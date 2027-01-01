import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';

/// Clean centered floating `Apply Now` CTA over a soft top-to-bottom fade
/// (no hard top divider, no glass blur) so scrolling text melts cleanly below.
class FloatingApplyBar extends StatelessWidget {
  final VoidCallback onApply;
  final String label;
  final bool isApplied;

  const FloatingApplyBar({
    super.key,
    required this.onApply,
    this.label = 'Apply Now',
    this.isApplied = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.52, 1.0],
                  colors: [
                    p.background.withValues(alpha: 0.0),
                    p.background.withValues(alpha: 0.88),
                    p.background,
                  ],
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(top: 28, bottom: 12),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 380),
              curve: Curves.easeOutCubic,
              builder: (context, t, child) => Opacity(
                opacity: t,
                child: Transform.translate(
                  offset: Offset(0, 16 * (1 - t)),
                  child: child,
                ),
              ),
              child: PressScale(
                onTap: onApply,
                pressedScale: 0.95,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 215,
                    maxWidth: 245,
                  ),
                  child: SnowCapOverlay(
                    borderRadius: 18,
                    thickness: 4.2,
                    horizontalInset: 14,
                    seed: 191,
                    child: Container(
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          p.accent,
                          Color.lerp(p.accent, Colors.white, 0.16)!,
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: p.accent.withValues(alpha: 0.32),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 320),
                      switchInCurve: const Cubic(0.18, 1.0, 0.30, 1.0),
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.88, end: 1.0)
                              .animate(anim),
                          child: child,
                        ),
                      ),
                      child: isApplied
                          ? Row(
                              key: const ValueKey('applied_label'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.check_circle_rounded,
                                  size: 18,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  context.l10n.t('Applied', 'បានដាក់ពាក្យ'),
                                  style: AppTextStyles.bodyMedium.copyWith(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.1,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            )
                          : Text(
                              label == 'Apply Now'
                                  ? context.l10n.applyNow
                                  : label,
                              key: const ValueKey('apply_now_label'),
                              style: AppTextStyles.bodyMedium.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.1,
                                color: Colors.white,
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
    );
  }
}
