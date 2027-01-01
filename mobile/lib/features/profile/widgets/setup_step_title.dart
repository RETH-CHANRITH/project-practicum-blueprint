import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';

/// Shared executive heading block for every Profile Setup step:
/// refined soft-tinted eyebrow pill, snappy letter-by-letter two-tone title,
/// and smooth fading subtitle with optional trailing badge.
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
  static const int _msPerLetter = 22;
  static const int _subtitleFadeMs = 280;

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
      duration: Duration(milliseconds: _total * _msPerLetter + _subtitleFadeMs),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<TextSpan> _spans(String text, int revealed, Color color) {
    final shown = revealed.clamp(0, text.length);
    return [
      TextSpan(
        text: text.substring(0, shown),
        style: TextStyle(color: color),
      ),
      TextSpan(
        text: text.substring(shown),
        style: const TextStyle(color: Colors.transparent),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final accentInk = isDark
        ? (Color.lerp(accent, Colors.white, 0.38) ?? accent)
        : accent;
    final textPrimary = isDark
        ? const Color(0xFFF8FAFC)
        : const Color(0xFF0F172A);
    final textSecondary = isDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final elapsedMs =
            (_controller.value * _controller.duration!.inMilliseconds);
        final letters = (elapsedMs / _msPerLetter).floor().clamp(0, _total);
        final subtitleT =
            ((elapsedMs - _total * _msPerLetter) / _subtitleFadeMs).clamp(
              0.0,
              1.0,
            );

        return SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.20 : 0.09),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: accentInk.withValues(alpha: isDark ? 0.36 : 0.16),
                    width: 0.9,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(widget.icon, size: 14, color: accentInk),
                    const SizedBox(width: 6),
                    Text(
                      widget.eyebrow.toUpperCase(),
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.15,
                        color: accentInk,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text.rich(
                TextSpan(
                  children: [
                    ..._spans(widget.title, letters, textPrimary),
                    const TextSpan(text: '\n'),
                    ..._spans(widget.accent, letters - _titleLen, accentInk),
                  ],
                ),
                textAlign: TextAlign.center,
                style: AppTextStyles.h1.copyWith(
                  fontSize: 26,
                  height: 1.15,
                  letterSpacing: -0.75,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Opacity(
                opacity: subtitleT,
                child: Transform.translate(
                  offset: Offset(0, 6 * (1 - subtitleT)),
                  child: Column(
                    children: [
                      Text(
                        widget.subtitle,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.bodySmall.copyWith(
                          fontSize: 13.8,
                          height: 1.45,
                          color: textSecondary,
                        ),
                      ),
                      if (widget.trailing != null) ...[
                        const SizedBox(height: 10),
                        widget.trailing!,
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
