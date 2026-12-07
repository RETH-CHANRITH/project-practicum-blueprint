import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Shared professional heading block for every Profile Setup step:
/// gradient icon badge + small caps eyebrow, a typewriter title that reveals
/// letter by letter (L → O → C ...), then the subtitle fades in.
class SetupStepTitle extends StatefulWidget {
  final IconData icon;
  final String eyebrow;
  final String title;
  final String accent;
  final String subtitle;
  final Widget? trailing;

  const SetupStepTitle({
    super.key,
    required this.icon,
    required this.eyebrow,
    required this.title,
    required this.accent,
    required this.subtitle,
    this.trailing,
  });

  @override
  State<SetupStepTitle> createState() => _SetupStepTitleState();
}

class _SetupStepTitleState extends State<SetupStepTitle>
    with SingleTickerProviderStateMixin {
  static const int _msPerLetter = 38;
  static const int _subtitleFadeMs = 380;

  late final AnimationController _controller;
  late final int _titleLen;
  late final int _total;

  @override
  void initState() {
    super.initState();
    _titleLen = widget.title.length;
    _total = _titleLen + widget.accent.length;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: _total * _msPerLetter + _subtitleFadeMs,
      ),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Splits [text] into a revealed part (colored) and a hidden part
  /// (transparent) so the layout never jumps while typing.
  List<TextSpan> _spans(String text, int revealed, Color color) {
    final shown = revealed.clamp(0, text.length);
    return [
      TextSpan(text: text.substring(0, shown), style: TextStyle(color: color)),
      TextSpan(
        text: text.substring(shown),
        style: const TextStyle(color: Colors.transparent),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final elapsedMs =
            (_controller.value * _controller.duration!.inMilliseconds);
        final letters = (elapsedMs / _msPerLetter).floor().clamp(0, _total);
        final subtitleT = ((elapsedMs - _total * _msPerLetter) /
                _subtitleFadeMs)
            .clamp(0.0, 1.0);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColors.primary, Color(0xFF22C58B)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.25),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(widget.icon, size: 16, color: Colors.white),
                ),
                const SizedBox(width: 10),
                Text(
                  widget.eyebrow.toUpperCase(),
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.3,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text.rich(
              TextSpan(
                children: [
                  ..._spans(widget.title, letters, AppColors.textPrimary),
                  const TextSpan(text: '\n'),
                  ..._spans(
                    widget.accent,
                    letters - _titleLen,
                    AppColors.primary,
                  ),
                ],
              ),
              style: AppTextStyles.h1.copyWith(
                fontSize: 28,
                height: 1.16,
                letterSpacing: -0.7,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            Opacity(
              opacity: subtitleT,
              child: Transform.translate(
                offset: Offset(0, 8 * (1 - subtitleT)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        widget.subtitle,
                        style: AppTextStyles.bodySmall.copyWith(
                          fontSize: 14,
                          height: 1.45,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    if (widget.trailing != null) ...[
                      const SizedBox(width: 12),
                      widget.trailing!,
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
