import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_text_styles.dart';

/// Executive top navigation bar for the 4-step Profile Setup Wizard:
/// circular back/close controls with a centered `Step X of N` pill.
class SetupStepHeader extends StatelessWidget {
  final int currentStep; // 0-indexed
  final int totalSteps;
  final VoidCallback? onBack;
  final VoidCallback onSkip;

  const SetupStepHeader({
    super.key,
    required this.currentStep,
    required this.totalSteps,
    this.onBack,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF111C2E) : Colors.white;
    final border = isDark ? const Color(0xFF223047) : const Color(0xFFE6EDF6);
    final textPrimary = isDark
        ? const Color(0xFFF1F5F9)
        : const Color(0xFF0F172A);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
      child: Row(
        children: [
          AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: onBack != null ? 1.0 : 0.0,
            child: IgnorePointer(
              ignoring: onBack == null,
              child: _HeaderCircleButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Previous step',
                surface: surface,
                border: border,
                iconColor: textPrimary,
                onTap: onBack,
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: border, width: 1.0),
                  boxShadow: isDark
                      ? null
                      : [
                          BoxShadow(
                            color: const Color(0xFF0F172A)
                                .withValues(alpha: 0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    'Step ${currentStep + 1} of $totalSteps',
                    key: ValueKey(currentStep),
                    style: AppTextStyles.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.1,
                      color: textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
          _HeaderCircleButton(
            icon: Icons.close_rounded,
            tooltip: 'Skip setup',
            surface: surface,
            border: border,
            iconColor: textPrimary,
            onTap: onSkip,
          ),
        ],
      ),
    );
  }
}

class _HeaderCircleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color surface;
  final Color border;
  final Color iconColor;
  final VoidCallback? onTap;

  const _HeaderCircleButton({
    required this.icon,
    required this.tooltip,
    required this.surface,
    required this.border,
    required this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 38,
      height: 38,
      child: Material(
        color: surface,
        shape: CircleBorder(side: BorderSide(color: border, width: 1.0)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          child: Tooltip(
            message: tooltip,
            child: Icon(icon, size: 19, color: iconColor),
          ),
        ),
      ),
    );
  }
}
