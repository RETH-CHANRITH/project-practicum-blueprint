import 'dart:async';
import 'package:flutter/material.dart';

/// Fades and slides its child up when first built, delayed by [index]
/// so lists reveal one item after another (staggered entrance).
class StaggeredEntrance extends StatefulWidget {
  final int index;
  final Widget child;
  final Duration step;
  final int maxStaggered;

  const StaggeredEntrance({
    super.key,
    required this.index,
    required this.child,
    this.step = const Duration(milliseconds: 70),
    this.maxStaggered = 6,
  });

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curve;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    );
    _curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
    final order = widget.index.clamp(0, widget.maxStaggered);
    _timer = Timer(widget.step * order, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _curve.value,
        child: Transform.translate(
          offset: Offset(0, 22 * (1 - _curve.value)),
          child: child,
        ),
      ),
    );
  }
}
