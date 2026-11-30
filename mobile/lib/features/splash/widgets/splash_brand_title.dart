import 'package:flutter/material.dart';
import '../../../core/theme/app_text_styles.dart';

/// Displays "JobMatch Cambodia" with a smooth, steady letter-by-letter reveal
/// ("J -> o -> b -> ...") without layout jitter, followed by a gentle subtitle fade.
class SplashBrandTitle extends StatelessWidget {
  final Animation<double> progress;

  const SplashBrandTitle({super.key, required this.progress});

  static const String _prefix = 'JobMatch ';
  static const String _accent = 'Cambodia';
  static const String _fullTitle = '$_prefix$_accent';

  @override
  Widget build(BuildContext context) {
    final baseStyle = AppTextStyles.h1.copyWith(
      fontSize: 27,
      letterSpacing: -0.6,
      color: Colors.white,
    );

    final subtitleFade = CurvedAnimation(
      parent: progress,
      curve: const Interval(0.78, 0.93, curve: Curves.easeOutCubic),
    );
    final subtitleSlide = Tween<Offset>(
      begin: const Offset(0, 0.16),
      end: Offset.zero,
    ).animate(subtitleFade);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: progress,
          builder: (context, _) {
            const start = 0.54;
            const end = 0.88;
            final t = ((progress.value - start) / (end - start)).clamp(0.0, 1.0);
            final count = _fullTitle.length;
            const charWindow = 0.18;

            return RichText(
              textAlign: TextAlign.center,
              text: TextSpan(
                style: baseStyle,
                children: List.generate(count, (i) {
                  final char = _fullTitle[i];
                  final charStart =
                      (i / count) * (1.0 - charWindow);
                  final localAlpha =
                      ((t - charStart) / charWindow).clamp(0.0, 1.0);
                  final isAccent = i >= _prefix.length;
                  final charColor = isAccent
                      ? const Color(0xFF5EEAD4)
                      : Colors.white;

                  return TextSpan(
                    text: char,
                    style: TextStyle(
                      color: charColor.withValues(alpha: localAlpha),
                    ),
                  );
                }),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        FadeTransition(
          opacity: subtitleFade,
          child: SlideTransition(
            position: subtitleSlide,
            child: Text(
              'AI-Assisted Job Aggregation & Matching',
              style: AppTextStyles.subtitle.copyWith(
                color: Colors.white.withValues(alpha: 0.78),
                fontSize: 13.5,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
