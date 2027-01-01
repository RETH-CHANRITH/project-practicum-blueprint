import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_text_styles.dart';

/// Tactile, theme-aware selectable chip or compact grid tile for Profile Setup.
class SetupSelectableChip extends StatefulWidget {
  final String label;
  final String? subtitle;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;
  final bool expand;
  final bool compact;

  const SetupSelectableChip({
    super.key,
    required this.label,
    this.subtitle,
    this.icon,
    required this.selected,
    required this.onTap,
    this.expand = false,
    this.compact = false,
  });

  @override
  State<SetupSelectableChip> createState() => _SetupSelectableChipState();
}

class _SetupSelectableChipState extends State<SetupSelectableChip> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final accentInk = isDark
        ? (Color.lerp(accent, Colors.white, 0.38) ?? accent)
        : accent;
    final accentDeep =
        Color.lerp(accent, const Color(0xFF0A2463), 0.22) ?? accent;
    final unselectedBg = isDark
        ? const Color(0xFF172235)
        : const Color(0xFFF8FAFD);
    final unselectedBorder = isDark
        ? const Color(0xFF25354E)
        : const Color(0xFFE3EAF4);
    final textPrimary = isDark
        ? const Color(0xFFF1F5F9)
        : const Color(0xFF0F172A);
    final textMuted = isDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);

    final isSelected = widget.selected;

    final content = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      padding: widget.subtitle != null
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 8)
          : EdgeInsets.symmetric(
              horizontal: widget.compact ? 12.5 : 14,
              vertical: widget.compact ? 9.5 : 11,
            ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        gradient: isSelected
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [accent, accentDeep],
              )
            : null,
        color: isSelected ? null : unselectedBg,
        border: Border.all(
          color: isSelected ? Colors.transparent : unselectedBorder,
          width: 1.0,
        ),
        boxShadow: isSelected
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.24),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: widget.subtitle != null
          ? Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? Colors.white : textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 10.8,
                    fontWeight: FontWeight.w500,
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.85)
                        : textMuted,
                  ),
                ),
              ],
            )
          : Row(
              mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.icon != null) ...[
                  Icon(
                    widget.icon,
                    size: 15.5,
                    color: isSelected ? Colors.white : accentInk,
                  ),
                  const SizedBox(width: 6.5),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodySmall.copyWith(
                      fontSize: widget.compact ? 12.8 : 13.2,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: isSelected ? Colors.white : textPrimary,
                    ),
                  ),
                ),
              ],
            ),
    );

    return AnimatedScale(
      scale: _pressed ? 0.96 : 1.0,
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: content,
      ),
    );
  }
}

/// Executive horizontal option tile with leading icon badge and animated check ring.
class SetupOptionTile extends StatefulWidget {
  final String label;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const SetupOptionTile({
    super.key,
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  State<SetupOptionTile> createState() => _SetupOptionTileState();
}

class _SetupOptionTileState extends State<SetupOptionTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final accentInk = isDark
        ? (Color.lerp(accent, Colors.white, 0.38) ?? accent)
        : accent;
    final accentDeep =
        Color.lerp(accent, const Color(0xFF0A2463), 0.22) ?? accent;
    final unselectedBg = isDark
        ? const Color(0xFF172235)
        : const Color(0xFFF8FAFD);
    final unselectedBorder = isDark
        ? const Color(0xFF25354E)
        : const Color(0xFFE3EAF4);
    final textPrimary = isDark
        ? const Color(0xFFF1F5F9)
        : const Color(0xFF0F172A);
    final textSecondary = isDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);

    final isSelected = widget.selected;

    return AnimatedScale(
      scale: _pressed ? 0.985 : 1.0,
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: isSelected
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [accent, accentDeep],
                  )
                : null,
            color: isSelected ? null : unselectedBg,
            border: Border.all(
              color: isSelected ? Colors.transparent : unselectedBorder,
              width: 1.0,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.24),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.18)
                      : accent.withValues(alpha: isDark ? 0.18 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  widget.icon,
                  size: 18,
                  color: isSelected ? Colors.white : accentInk,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.label,
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isSelected ? Colors.white : textPrimary,
                      ),
                    ),
                    const SizedBox(height: 1.5),
                    Text(
                      widget.subtitle,
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 12,
                        color: isSelected
                            ? Colors.white.withValues(alpha: 0.86)
                            : textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: isSelected
                    ? const Icon(
                        Icons.check_circle_rounded,
                        key: ValueKey('checked'),
                        size: 21,
                        color: Colors.white,
                      )
                    : Container(
                        key: const ValueKey('unchecked'),
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: unselectedBorder,
                            width: 1.6,
                          ),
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
