import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';

/// Shared theme-aware executive section card for the 4-step Profile Setup flow.
/// Uses crisp solid surfaces (no glassmorphism) with hairline borders and
/// an optional live selection pill badge in the header row.
class SetupSectionCard extends StatelessWidget {
  final String? title;
  final String? badgeText;
  final bool badgeHighlighted;
  final Widget child;
  final EdgeInsetsGeometry padding;

  const SetupSectionCard({
    super.key,
    this.title,
    this.badgeText,
    this.badgeHighlighted = true,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final accentInk = isDark
        ? (Color.lerp(accent, Colors.white, 0.38) ?? accent)
        : accent;
    final surface = isDark ? const Color(0xFF111C2E) : Colors.white;
    final border = isDark ? const Color(0xFF223047) : const Color(0xFFE6EDF6);
    final titleColor = isDark
        ? const Color(0xFFF1F5F9)
        : const Color(0xFF0F172A);
    final mutedText = isDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);

    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border, width: 1.0),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.035),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.02),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null || badgeText != null) ...[
            LayoutBuilder(
              builder: (context, constraints) {
                return Row(
                  children: [
                    if (title != null)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: badgeText != null
                              ? constraints.maxWidth * 0.56
                              : constraints.maxWidth,
                        ),
                        child: Text(
                          title!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodyMedium.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.1,
                            color: titleColor,
                          ),
                        ),
                      ),
                    if (title != null && badgeText != null)
                      const SizedBox(width: 8),
                    if (badgeText != null)
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: badgeHighlighted
                                  ? accent.withValues(
                                      alpha: isDark ? 0.22 : 0.09,
                                    )
                                  : (isDark
                                        ? const Color(0xFF1A2639)
                                        : const Color(0xFFF1F5F9)),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: badgeHighlighted
                                    ? accentInk.withValues(
                                        alpha: isDark ? 0.38 : 0.20,
                                      )
                                    : border,
                                width: 0.9,
                              ),
                            ),
                            child: Text(
                              badgeText!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption.copyWith(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: badgeHighlighted ? accentInk : mutedText,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
          ],
          child,
        ],
      ),
    );
  }
}
