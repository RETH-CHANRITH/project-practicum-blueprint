import 'package:flutter/cupertino.dart';
import 'swipe_back_route.dart';

/// Centralized page transitions combining interactive right-to-left
/// parallax swipe-back slides with a smooth fade-scale transition for hero reveals.
class AppPageRoutes {
  AppPageRoutes._();

  /// Smooth interactive right-to-left push transition with finger-tracking
  /// left-edge swipe-back on both iOS and Android.
  static Route<T> slideRightToLeft<T>({
    required Widget page,
    required RouteSettings settings,
    Duration duration = const Duration(milliseconds: 360),
    Duration reverseDuration = const Duration(milliseconds: 300),
  }) {
    return SwipeBackRoute<T>(
      builder: (_) => page,
      settings: settings,
      duration: duration,
      reverseDuration: reverseDuration,
    );
  }

  /// Soft dissolve + gentle depth scale used when transitioning out of Splash.
  static Route<T> fadeScale<T>({
    required Widget page,
    required RouteSettings settings,
    Duration duration = const Duration(milliseconds: 460),
  }) {
    return PageRouteBuilder<T>(
      settings: settings,
      transitionDuration: duration,
      reverseTransitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (context, animation, secondaryAnimation) =>
          RepaintBoundary(child: page),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }
}
