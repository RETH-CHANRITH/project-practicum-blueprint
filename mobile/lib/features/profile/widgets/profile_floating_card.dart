import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme_colors.dart';

/// Presents any Profile modal sheet as a centered floating rounded card
/// (matching Filter Jobs) with a silky Left-to-Right slide + scale + fade
/// transform, frosted blur backdrop, keyboard lift, and swipe-left-to-dismiss.
Future<T?> showProfileFloatingCard<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  String barrierLabel = 'Profile Sheet',
  double maxHeightFactor = 0.84,
}) {
  HapticFeedback.selectionClick();
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (dialogContext, _, _) {
      final size = MediaQuery.of(dialogContext).size;
      final keyboardInset = MediaQuery.of(dialogContext).viewInsets.bottom;
      final cardWidth = math.min(size.width - 28, 404.0);
      final maxCardHeight = math.max(
        260.0,
        (size.height - keyboardInset) * maxHeightFactor,
      );

      return AnimatedPadding(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Align(
              alignment: Alignment.center,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: cardWidth,
                  maxHeight: maxCardHeight,
                ),
                child: _SwipeableLeftToRightCard(child: builder(dialogContext)),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final slideCurve = CurvedAnimation(
        parent: animation,
        curve: const Cubic(0.18, 1.0, 0.30, 1.0),
        reverseCurve: const Cubic(0.40, 0.0, 0.22, 1.0),
      );
      final fadeCurve = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOut,
        reverseCurve: Curves.easeIn,
      );

      return AnimatedBuilder(
        animation: animation,
        child: RepaintBoundary(child: child),
        builder: (context, cachedChild) {
          final t = slideCurve.value.clamp(0.0, 1.0);
          final fade = fadeCurve.value.clamp(0.0, 1.0);
          final blurSigma = 8.0 * fade;
          final scale = 0.91 + (0.09 * t);
          final slideDx = -1.04 * (1.0 - t);

          final scrim = Container(
            color: const Color(0xFF070E1C).withValues(alpha: 0.44 * fade),
          );

          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).maybePop(),
                  child: blurSigma > 0.25
                      ? BackdropFilter(
                          filter: ImageFilter.blur(
                            sigmaX: blurSigma,
                            sigmaY: blurSigma,
                          ),
                          child: scrim,
                        )
                      : scrim,
                ),
              ),
              FractionalTranslation(
                translation: Offset(slideDx, 0.0),
                child: Transform.scale(
                  scale: scale,
                  alignment: Alignment.center,
                  child: Opacity(
                    opacity: (fade * 1.15).clamp(0.0, 1.0),
                    child: cachedChild,
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

class _SwipeableLeftToRightCard extends StatefulWidget {
  final Widget child;

  const _SwipeableLeftToRightCard({required this.child});

  @override
  State<_SwipeableLeftToRightCard> createState() =>
      _SwipeableLeftToRightCardState();
}

class _SwipeableLeftToRightCardState extends State<_SwipeableLeftToRightCard>
    with SingleTickerProviderStateMixin {
  double _dragOffsetX = 0.0;
  late final AnimationController _snapController;
  Animation<double>? _snapAnim;

  @override
  void initState() {
    super.initState();
    _snapController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 240),
        )..addListener(() {
          if (_snapAnim != null && mounted) {
            setState(() => _dragOffsetX = _snapAnim!.value);
          }
        });
  }

  @override
  void dispose() {
    _snapController.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final next = _dragOffsetX + details.delta.dx;
    // Allow dragging left to dismiss (and gentle rubber-band to the right)
    setState(() {
      _dragOffsetX = next <= 0 ? next : next * 0.18;
    });
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0.0;
    if (_dragOffsetX < -95 || velocity < -620) {
      HapticFeedback.selectionClick();
      Navigator.of(context).maybePop();
      return;
    }
    _snapAnim = Tween<double>(begin: _dragOffsetX, end: 0.0).animate(
      CurvedAnimation(
        parent: _snapController,
        curve: const Cubic(0.20, 1.0, 0.30, 1.0),
      ),
    );
    _snapController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final outerMq = MediaQuery.of(context);
    final dragRatio = (_dragOffsetX.abs() / 280.0).clamp(0.0, 1.0);
    final dragScale = 1.0 - (dragRatio * 0.05);

    return GestureDetector(
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      child: Transform.translate(
        offset: Offset(_dragOffsetX, 0),
        child: Transform.scale(
          scale: dragScale,
          child: Opacity(
            opacity: (1.0 - dragRatio * 0.35).clamp(0.55, 1.0),
            child: Material(
              color: Colors.transparent,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: p.isDark
                        ? Colors.white.withValues(alpha: 0.10)
                        : Colors.black.withValues(alpha: 0.06),
                    width: 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF040B1A)
                          .withValues(alpha: p.isDark ? 0.56 : 0.20),
                      blurRadius: 34,
                      offset: const Offset(0, 16),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: MediaQuery(
                    data: outerMq.copyWith(
                      padding: outerMq.padding.copyWith(bottom: 0),
                      viewPadding: outerMq.viewPadding.copyWith(bottom: 0),
                      viewInsets: outerMq.viewInsets.copyWith(bottom: 0),
                    ),
                    child: widget.child,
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
