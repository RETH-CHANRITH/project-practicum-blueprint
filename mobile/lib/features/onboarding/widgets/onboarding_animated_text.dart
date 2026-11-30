import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Displays the onboarding category kicker pill, a smooth character-by-character
/// headline reveal (with zero center-alignment jitter), and a staggered subtitle.
class OnboardingAnimatedText extends StatefulWidget {
  final String tag;
  final String titlePrefix;
  final String titleAccent;
  final String description;
  final bool isActive;
  final Color titleColor;
  final Color accentColor;
  final Color subtitleColor;

  const OnboardingAnimatedText({
    super.key,
    required this.tag,
    required this.titlePrefix,
    required this.titleAccent,
    required this.description,
    required this.isActive,
    this.titleColor = const Color(0xFF161D2B),
    this.accentColor = const Color(0xFF2B7AE8),
    this.subtitleColor = const Color(0xFF64748B),
  });

  @override
  State<OnboardingAnimatedText> createState() => _OnboardingAnimatedTextState();
}

class _OnboardingAnimatedTextState extends State<OnboardingAnimatedText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2100),
    );
    if (widget.isActive) {
      _controller.forward();
    } else {
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant OnboardingAnimatedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _controller.forward(from: 0.0);
    } else if (!widget.isActive && oldWidget.isActive) {
      // Keep neighboring swiped-away slide readable during drag transitions.
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<TextSpan> _buildLetterSpans(double revealProgress) {
    final fullText = '${widget.titlePrefix}${widget.titleAccent}';
    final prefixLen = widget.titlePrefix.length;
    final total = fullText.length;
    final exactCursor = revealProgress * total;

    final spans = <TextSpan>[];
    for (var i = 0; i < total; i++) {
      final charOpacity = (exactCursor - i).clamp(0.0, 1.0);
      final baseColor =
          i < prefixLen ? widget.titleColor : widget.accentColor;
      spans.add(
        TextSpan(
          text: fullText[i],
          style: TextStyle(
            color: baseColor.withValues(alpha: charOpacity),
          ),
        ),
      );
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final titleCurve = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.78, curve: Curves.linear),
    );
    final subtitleCurve = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.55, 1.0, curve: Curves.easeOutCubic),
    );

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final subProgress = subtitleCurve.value;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF5FF),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                widget.tag,
                style: GoogleFonts.inter(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: widget.accentColor,
                  letterSpacing: 0.9,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text.rich(
              TextSpan(
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 25,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                  height: 1.22,
                ),
                children: _buildLetterSpans(titleCurve.value),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Opacity(
              opacity: subProgress,
              child: Transform.translate(
                offset: Offset(0, (1.0 - subProgress) * 8.0),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 315),
                  child: Text(
                    widget.description,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: widget.subtitleColor,
                      height: 1.6,
                      letterSpacing: 0.05,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
