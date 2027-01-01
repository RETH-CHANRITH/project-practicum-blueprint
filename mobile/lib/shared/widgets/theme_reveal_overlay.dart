import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Silky circular expand reveal transition (60/120fps) with a luminous wave rim:
/// - **Light → Dark** AND **Dark → Light** BOTH sweep smoothly outward from
///   top-right (`0px → maxRadius`) using `Cubic(0.22, 1.0, 0.36, 1.0)` (560ms),
///   giving Light Mode the exact same dynamic, fluid feel as Dark Mode.
class ThemeRevealOverlay extends StatefulWidget {
  final Widget child;

  const ThemeRevealOverlay({
    super.key,
    required this.child,
  });

  static ThemeRevealOverlayState? of(BuildContext context) =>
      context.findAncestorStateOfType<ThemeRevealOverlayState>();

  static bool isRevealing(BuildContext context) =>
      of(context)?._isAnimating ?? false;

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
  bool _shrinkOldToOrigin = false;
  Offset? _customOrigin;
  Timer? _pendingTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    );
    // Exact Admin Dashboard easing curve: cubic-bezier(0.22, 1, 0.36, 1)
    _curve = CurvedAnimation(
      parent: _controller,
      curve: const Cubic(0.22, 1.0, 0.36, 1.0),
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
    _customOrigin = null;
    _controller.value = 0.0;
    if (mounted) {
      setState(() => _isAnimating = false);
    }
  }

  @override
  void dispose() {
    _pendingTimer?.cancel();
    _oldSnapshot?.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Waits briefly for a dismissing floating modal card to finish sliding off
  /// screen so the captured old-theme snapshot is 100% clean (zero ghost card),
  /// then executes the Admin-style bidirectional Zoom-Out / Zoom-In sweep.
  void animateAfterModalDismiss(
    Future<void> Function() applyThemeChange, {
    Duration delay = const Duration(milliseconds: 240),
    bool? shrinkOldToOrigin,
    Offset? origin,
  }) {
    _pendingTimer?.cancel();
    _pendingTimer = Timer(delay, () {
      if (!mounted) return;
      unawaited(
        animateThemeChange(
          applyThemeChange,
          shrinkOldToOrigin: shrinkOldToOrigin,
          origin: origin,
        ),
      );
    });
  }

  /// Captures the clean current screen, applies [applyThemeChange], waits one
  /// frame for the new theme to paint crisply, and runs the 520ms Zoom-Out
  /// (expanding circle) or Zoom-In (shrinking circle) reveal at 60/120fps.
  Future<void> animateThemeChange(
    Future<void> Function() applyThemeChange, {
    bool? shrinkOldToOrigin,
    Offset? origin,
  }) async {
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
    // Reset progress to 0.0 BEFORE showing _oldSnapshot so Frame 0 covers 100%
    // of the screen seamlessly with zero 1-frame flash on repeat switches.
    _controller.value = 0.0;
    setState(() {
      _oldSnapshot = captured;
      _customOrigin = origin;
      _shrinkOldToOrigin = shrinkOldToOrigin ?? false;
      _isAnimating = true;
    });

    await applyThemeChange();
    if (!mounted) {
      _disposeSnapshot();
      return;
    }

    // Start the luminous expand wave on the very next frame after the new theme
    // paints so frame 0 reveals the crisp finished Light/Dark theme smoothly.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isAnimating) return;
      final resolvedShrink = shrinkOldToOrigin ?? false;
      if (resolvedShrink != _shrinkOldToOrigin) {
        setState(() => _shrinkOldToOrigin = resolvedShrink);
      }
      _controller.forward(from: 0.0);
    });
  }

  Offset _resolveOrigin(Size size, double topInset) {
    return _customOrigin ?? Offset(size.width - 34.0, topInset + 28.0);
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final topInset = MediaQuery.of(context).padding.top;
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
                final progress = _curve.value;
                return LayoutBuilder(
                  builder: (_, constraints) {
                    final size = constraints.biggest;
                    final origin = _resolveOrigin(size, topInset);
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipPath(
                          clipper: _BidirectionalZoomRevealClipper(
                            progress: progress,
                            origin: origin,
                            shrinkOldToOrigin: _shrinkOldToOrigin,
                          ),
                          child: RawImage(
                            image: _oldSnapshot,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                          ),
                        ),
                        CustomPaint(
                          painter: _RevealWaveRimPainter(
                            progress: progress,
                            origin: origin,
                            shrinkOldToOrigin: _shrinkOldToOrigin,
                            accentColor: accent,
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}

double _computeMaxRadius(Size size, Offset origin) {
  final dx = math.max(origin.dx, size.width - origin.dx);
  final dy = math.max(origin.dy, size.height - origin.dy);
  return math.sqrt(dx * dx + dy * dy) * 1.04;
}

/// Bidirectional circular clipper matching Admin Dashboard's View Transition:
/// - `shrinkOldToOrigin == false` (Light → Dark): cuts an expanding hole
///   (`0 → maxRadius`) out of the old snapshot so Dark zooms outward.
/// - `shrinkOldToOrigin == true` (Dark → Light): clips the old Dark snapshot
///   to a shrinking circle (`maxRadius → 0`) collapsing inward into [origin].
class _BidirectionalZoomRevealClipper extends CustomClipper<Path> {
  final double progress;
  final Offset origin;
  final bool shrinkOldToOrigin;

  const _BidirectionalZoomRevealClipper({
    required this.progress,
    required this.origin,
    required this.shrinkOldToOrigin,
  });

  @override
  Path getClip(Size size) {
    final maxRadius = _computeMaxRadius(size, origin);
    if (shrinkOldToOrigin) {
      // Dark -> Light: old Dark circle shrinks inward to 0px
      final radius = (maxRadius * (1.0 - progress)).clamp(0.0, maxRadius);
      return Path()..addOval(Rect.fromCircle(center: origin, radius: radius));
    }

    // Light -> Dark: new Dark circle expands outward from 0px -> maxRadius
    final radius = (maxRadius * progress).clamp(0.0, maxRadius);
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addOval(Rect.fromCircle(center: origin, radius: radius));
  }

  @override
  bool shouldReclip(covariant _BidirectionalZoomRevealClipper oldClipper) =>
      oldClipper.progress != progress ||
      oldClipper.origin != origin ||
      oldClipper.shrinkOldToOrigin != shrinkOldToOrigin;
}

/// Delicate luminous wave rim riding the expanding or shrinking frontier so the
/// Zoom-Out / Zoom-In sweep feels fluid and alive at 60/120fps.
class _RevealWaveRimPainter extends CustomPainter {
  final double progress;
  final Offset origin;
  final bool shrinkOldToOrigin;
  final Color accentColor;

  const _RevealWaveRimPainter({
    required this.progress,
    required this.origin,
    required this.shrinkOldToOrigin,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.01 || progress >= 0.99) return;
    final maxRadius = _computeMaxRadius(size, origin);
    final radius = shrinkOldToOrigin
        ? maxRadius * (1.0 - progress)
        : maxRadius * progress;
    if (radius <= 1.0) return;

    final edgeFade = math.sin(progress * math.pi).clamp(0.0, 1.0);

    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11.0
      ..color = accentColor.withValues(alpha: 0.28 * edgeFade)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9.0);
    canvas.drawCircle(origin, radius, glowPaint);

    final crispPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = Colors.white.withValues(alpha: 0.58 * edgeFade);
    canvas.drawCircle(origin, radius, crispPaint);
  }

  @override
  bool shouldRepaint(covariant _RevealWaveRimPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.origin != origin ||
      oldDelegate.shrinkOldToOrigin != shrinkOldToOrigin ||
      oldDelegate.accentColor != accentColor;
}
