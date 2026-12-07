import 'package:flutter/cupertino.dart';

/// Buttery-smooth interactive right-to-left parallax route with full-screen
/// finger-tracking swipe-back physics (start swiping right from anywhere on the
/// screen — middle, left, or right — with zero snap/jump on release).
class SwipeBackRoute<T> extends PageRoute<T> {
  final WidgetBuilder builder;
  final Duration customDuration;
  final Duration customReverseDuration;

  static const double _popThreshold = 0.28;
  static const double _flingVelocityThreshold = 420.0;

  SwipeBackRoute({
    required this.builder,
    required RouteSettings super.settings,
    Duration duration = const Duration(milliseconds: 360),
    Duration reverseDuration = const Duration(milliseconds: 300),
  })  : customDuration = duration,
        customReverseDuration = reverseDuration;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  bool get opaque => true;

  @override
  Duration get transitionDuration => customDuration;

  @override
  Duration get reverseTransitionDuration => customReverseDuration;

  /// Updates the route transition animation value 1:1 with the user's finger.
  void updateSwipeProgress(double value) {
    controller?.value = value.clamp(0.0, 1.0);
  }

  /// Smoothly completes the swipe from the exact finger-release pixel
  /// (keeping linearTransition active until settled so there is ZERO snap/jump).
  Future<void> finishSwipe({
    required double flingVelocity,
    required double screenWidth,
  }) async {
    final nav = navigator;
    final ctrl = controller;
    if (nav == null || ctrl == null) return;

    final shouldPop =
        ctrl.value < (1.0 - _popThreshold) || flingVelocity > _flingVelocityThreshold;

    // Velocity-scaled smooth settling duration (faster flick = snappier finish)
    final speedFactor = screenWidth > 0
        ? (flingVelocity.abs() / screenWidth).clamp(0.5, 4.0)
        : 1.0;

    if (shouldPop) {
      final remaining = ctrl.value.clamp(0.0, 1.0);
      final ms = (remaining * 280 / speedFactor).round().clamp(110, 280);
      try {
        await ctrl.animateBack(
          0.0,
          duration: Duration(milliseconds: ms),
          curve: Curves.easeOutCubic,
        );
      } finally {
        nav.didStopUserGesture();
        if (isActive && canPop) {
          nav.pop();
        }
      }
    } else {
      final remaining = (1.0 - ctrl.value).clamp(0.0, 1.0);
      final ms = (remaining * 260).round().clamp(140, 260);
      try {
        await ctrl.animateTo(
          1.0,
          duration: Duration(milliseconds: ms),
          curve: Curves.easeOutCubic,
        );
      } finally {
        nav.didStopUserGesture();
      }
    }
  }

  /// Smoothly springs back to full screen if the drag is cancelled.
  Future<void> cancelSwipe() async {
    final nav = navigator;
    final ctrl = controller;
    if (nav == null || ctrl == null) return;
    try {
      await ctrl.animateTo(
        1.0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    } finally {
      nav.didStopUserGesture();
    }
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return RepaintBoundary(child: builder(context));
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final linearTransition = navigator?.userGestureInProgress ?? false;
    final pageTransition = CupertinoPageTransition(
      primaryRouteAnimation: animation,
      secondaryRouteAnimation: secondaryAnimation,
      linearTransition: linearTransition,
      child: child,
    );

    if (!canPop || isFirst) {
      return pageTransition;
    }

    return _InteractiveFullScreenSwipeBack(
      route: this,
      child: pageTransition,
    );
  }
}

class _InteractiveFullScreenSwipeBack extends StatefulWidget {
  final SwipeBackRoute<dynamic> route;
  final Widget child;

  const _InteractiveFullScreenSwipeBack({
    required this.route,
    required this.child,
  });

  @override
  State<_InteractiveFullScreenSwipeBack> createState() =>
      _InteractiveFullScreenSwipeBackState();
}

class _InteractiveFullScreenSwipeBackState
    extends State<_InteractiveFullScreenSwipeBack> {
  bool _isDragging = false;
  double _dragDistance = 0.0;

  void _onDragUpdate(DragUpdateDetails details) {
    final nav = widget.route.navigator;
    if (nav == null || !widget.route.canPop) return;

    // Start gesture on first rightward horizontal drag from anywhere on screen
    if (!_isDragging) {
      if (details.delta.dx <= 0 || nav.userGestureInProgress) return;
      _isDragging = true;
      _dragDistance = 0.0;
      nav.didStartUserGesture();
    }

    final width = MediaQuery.sizeOf(context).width;
    if (width <= 0) return;

    _dragDistance = (_dragDistance + details.delta.dx).clamp(0.0, width);
    widget.route.updateSwipeProgress(1.0 - (_dragDistance / width));
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    _isDragging = false;
    final width = MediaQuery.sizeOf(context).width;
    widget.route.finishSwipe(
      flingVelocity: details.primaryVelocity ?? 0.0,
      screenWidth: width,
    );
  }

  void _onDragCancel() {
    if (!_isDragging) return;
    _isDragging = false;
    widget.route.cancelSwipe();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      onHorizontalDragCancel: _onDragCancel,
      child: widget.child,
    );
  }
}
