import 'package:flutter/material.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../utils/source_attribution_helper.dart';

/// Smoothly animated source attribution subtitle (e.g.,
/// `Telegram (@internshipscambodia) • 2h ago` or `CamHR • 1d ago`).
class SourceCreditLabel extends StatelessWidget {
  final String source;
  final String? sourceUrl;
  final String postedTimeAgo;

  const SourceCreditLabel({
    super.key,
    required this.source,
    this.sourceUrl,
    required this.postedTimeAgo,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final credit = SourceAttributionHelper.formatSourceCredit(
      source: source,
      sourceUrl: sourceUrl,
    );
    final subtitle = '$credit  •  $postedTimeAgo';

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.14),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: Text(
        subtitle,
        key: ValueKey(subtitle),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.caption.copyWith(
          fontSize: 12,
          color: p.textMuted,
        ),
      ),
    );
  }
}
