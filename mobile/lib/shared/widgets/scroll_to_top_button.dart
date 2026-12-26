import 'package:flutter/material.dart';
import '../../core/theme/app_theme_colors.dart';
import '../../features/navigation/widgets/nav_bar_visibility_scope.dart';
import 'press_scale.dart';

/// Smooth floating Scroll-to-Top (`↑`) arrow button that fades and scales in
/// once the user scrolls past [showAfterOffset], and smoothly animates back
/// to offset `0` on tap.
class ScrollToTopButton extends StatefulWidget {
  final ScrollController controller;
  final double showAfterOffset;
  final double bottomOffset;

  const ScrollToTopButton({
    super.key,
    required this.controller,
    this.showAfterOffset = 240.0,
    this.bottomOffset = 118.0,
  });

  @override
  State<ScrollToTopButton> createState() => _ScrollToTopButtonState();
}

class _ScrollToTopButtonState extends State<ScrollToTopButton> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant ScrollToTopButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    if (widget.controller.positions.length != 1) return;
    final shouldShow =
        widget.controller.positions.first.pixels >= widget.showAfterOffset;
    if (shouldShow != _visible && mounted) {
      setState(() => _visible = shouldShow);
    }
  }

  void _scrollToTop() {
    if (widget.controller.positions.length != 1) return;
    widget.controller.animateTo(
      0.0,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final navBarVisible = NavBarVisibilityScope.isVisibleOf(context);
    final targetBottom = navBarVisible
        ? widget.bottomOffset + (safeBottom > 0 ? 8 : 0)
        : (safeBottom > 0 ? safeBottom + 18 : 28.0);

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      left: 0,
      right: 0,
      bottom: targetBottom,
      child: Center(
        child: IgnorePointer(
          ignoring: !_visible,
          child: AnimatedSlide(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            offset: _visible ? Offset.zero : const Offset(0, 0.35),
            child: AnimatedScale(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              scale: _visible ? 1.0 : 0.8,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                opacity: _visible ? 1.0 : 0.0,
                child: PressScale(
                  onTap: _scrollToTop,
                  pressedScale: 0.92,
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: p.accent,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.9),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: p.accent.withValues(alpha: 0.3),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.keyboard_arrow_up_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
