import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Telegram-style circular reveal transition that smoothly expands the new
/// Light or Dark theme outward from the top-left corner across to the right.
class ThemeRevealOverlay extends StatefulWidget {
  final Widget child;

  const ThemeRevealOverlay({
    super.key,
    required this.child,
  });

  static ThemeRevealOverlayState? of(BuildContext context) =>
      context.findAncestorStateOfType<ThemeRevealOverlayState>();

  @override
  State<ThemeRevealOverlay> createState() => ThemeRevealOverlayState();
}

class ThemeRevealOverlayState extends State<ThemeRevealOverlay>
    with SingleTickerProviderStateMixin {
  final GlobalKey _boundaryKey = GlobalKey();
  late final AnimationController _controller;
  late final Animation<double> _curve;

  ui.Image? _oldSnapshot;
  bool _isAnimating = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 580),
    );
    _curve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubic,
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _disposeSnapshot();
      }
    });
  }

  void _disposeSnapshot() {
    _oldSnapshot?.dispose();
    _oldSnapshot = null;
    if (mounted) {
      setState(() => _isAnimating = false);
    }
  }

  @override
  void dispose() {
    _oldSnapshot?.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Captures the current screen, invokes [applyThemeChange] to switch the live
  /// theme underneath, and sweeps the new theme outward from top-left to right.
  Future<void> animateThemeChange(Future<void> Function() applyThemeChange) async {
    if (_isAnimating) {
      await applyThemeChange();
      return;
    }

    ui.Image? captured;
    try {
      final boundary = _boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary != null && boundary.hasSize) {
        final dpr = MediaQuery.of(context).devicePixelRatio;
        captured = await boundary.toImage(pixelRatio: dpr.clamp(1.0, 2.5));
      }
    } catch (_) {
      captured = null;
    }

    if (captured == null || !mounted) {
      await applyThemeChange();
      return;
    }

    _oldSnapshot?.dispose();
    setState(() {
      _oldSnapshot = captured;
      _isAnimating = true;
    });

    await applyThemeChange();
    if (!mounted) {
      _disposeSnapshot();
      return;
    }

    _controller.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          key: _boundaryKey,
          child: widget.child,
        ),
        if (_isAnimating && _oldSnapshot != null)
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _curve,
              builder: (context, _) {
                return ClipPath(
                  clipper: _TopRightInverseRevealClipper(
                    progress: _curve.value,
                  ),
                  child: RawImage(
                    image: _oldSnapshot,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: double.infinity,
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Clips the old-theme snapshot to everything OUTSIDE an expanding circle
/// originating from the top-right corner, revealing the new theme sweeping
/// smoothly from top-right toward the left and bottom-left.
class _TopRightInverseRevealClipper extends CustomClipper<Path> {
  final double progress;

  _TopRightInverseRevealClipper({required this.progress});

  @override
  Path getClip(Size size) {
    final maxRadius = math.sqrt(
          size.width * size.width + size.height * size.height,
        ) *
        1.04;
    final radius = maxRadius * progress;

    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addOval(
        Rect.fromCircle(
          center: Offset(size.width, 0),
          radius: radius,
        ),
      );
    return path;
  }

  @override
  bool shouldReclip(covariant _TopRightInverseRevealClipper oldClipper) =>
      oldClipper.progress != progress;
}
