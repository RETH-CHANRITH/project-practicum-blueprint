import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';

/// Dynamic animated AI thinking bubble with 3-dot wave motion and rotating
/// bilingual RAG status phases ("Scanning live jobs..." -> "Matching profile...").
class AiTypingBubble extends StatefulWidget {
  const AiTypingBubble({super.key});

  @override
  State<AiTypingBubble> createState() => _AiTypingBubbleState();
}

class _AiTypingBubbleState extends State<AiTypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveCtrl;
  Timer? _phaseTimer;
  int _phaseIndex = 0;

  @override
  void initState() {
    super.initState();
    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
    _phaseTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) {
      if (!mounted) return;
      setState(() {
        _phaseIndex = (_phaseIndex + 1) % 3;
      });
    });
  }

  @override
  void dispose() {
    _phaseTimer?.cancel();
    _waveCtrl.dispose();
    super.dispose();
  }

  String _phaseLabel(BuildContext context) {
    final l10n = context.l10n;
    switch (_phaseIndex) {
      case 0:
        return l10n.t('Scanning live Cambodia jobs…', 'កំពុងស្វែងរកការងារថ្មីៗ…');
      case 1:
        return l10n.t('Matching your skills & profile…', 'កំពុងផ្គូផ្គងជំនាញ និងប្រវត្តិរូប…');
      default:
        return l10n.t('Drafting personalized advice…', 'កំពុងរៀបចំការណែនាំសម្រាប់អ្នក…');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(-(1 - t) * 14, (1 - t) * 6),
          child: child,
        ),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(6),
              bottomRight: Radius.circular(18),
            ),
            border: Border.all(color: p.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: _waveCtrl,
                builder: (context, _) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(3, (i) {
                      final phase = (_waveCtrl.value * 2 * math.pi) - (i * 0.75);
                      final lift = math.max(0.0, math.sin(phase));
                      return Padding(
                        padding: EdgeInsets.only(right: i < 2 ? 4 : 0),
                        child: Transform.translate(
                          offset: Offset(0, -lift * 4.5),
                          child: Container(
                            width: 6.5,
                            height: 6.5,
                            decoration: BoxDecoration(
                              color: p.accent.withValues(alpha: 0.45 + lift * 0.55),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      );
                    }),
                  );
                },
              ),
              const SizedBox(width: 11),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.25),
                      end: Offset.zero,
                    ).animate(anim),
                    child: child,
                  ),
                ),
                child: Text(
                  _phaseLabel(context),
                  key: ValueKey<int>(_phaseIndex),
                  style: AppTextStyles.bodySmall.copyWith(
                    fontSize: 12.2,
                    color: p.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
