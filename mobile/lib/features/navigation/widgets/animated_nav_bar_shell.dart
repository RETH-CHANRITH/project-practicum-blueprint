import 'package:flutter/material.dart';
import 'floating_nav_bar.dart';

/// Smoothly animates the [FloatingNavBar] out (downward slide + soft scale + fade)
/// when scrolling down into a feed, and glides it smoothly back up when scrolling up.
class AnimatedNavBarShell extends StatefulWidget {
  final bool isVisible;
  final int currentIndex;
  final double pagePosition;
  final ValueChanged<int> onSelect;
  final int savedCount;

  const AnimatedNavBarShell({
    super.key,
    required this.isVisible,
    required this.currentIndex,
    required this.pagePosition,
    required this.onSelect,
    this.savedCount = 0,
  });

  @override
  State<AnimatedNavBarShell> createState() => _AnimatedNavBarShellState();
}

class _AnimatedNavBarShellState extends State<AnimatedNavBarShell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      reverseDuration: const Duration(milliseconds: 280),
      value: widget.isVisible ? 1.0 : 0.0,
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
  }

  @override
  void didUpdateWidget(covariant AnimatedNavBarShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isVisible != widget.isVisible) {
      if (widget.isVisible) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !widget.isVisible,
      child: AnimatedBuilder(
        animation: _curved,
        builder: (context, child) {
          final t = _curved.value;
          final translateY = (1.0 - t) * 110.0;
          final scale = 0.92 + (0.08 * t);
          return Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, translateY),
              child: Transform.scale(
                scale: scale,
                alignment: Alignment.bottomCenter,
                child: child,
              ),
            ),
          );
        },
        child: FloatingNavBar(
          currentIndex: widget.currentIndex,
          pagePosition: widget.pagePosition,
          onSelect: widget.onSelect,
          savedCount: widget.savedCount,
        ),
      ),
    );
  }
}
