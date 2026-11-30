import 'package:flutter/cupertino.dart';

/// Centralized native iOS-style (Cupertino) right-to-left page transitions with
/// signature iPhone parallax (-1/3 outgoing shift), edge gradient shadow, and
/// interactive swipe-back gesture support across every route in the app.
class AppPageRoutes {
  AppPageRoutes._();

  /// Genuine iPhone right-to-left push/replace transition with customizable timing.
  static Route<T> slideRightToLeft<T>({
    required Widget page,
    required RouteSettings settings,
    Duration duration = const Duration(milliseconds: 500),
    Duration reverseDuration = const Duration(milliseconds: 420),
  }) {
    return _CupertinoSlideRoute<T>(
      builder: (_) => page,
      settings: settings,
      duration: duration,
      reverseDuration: reverseDuration,
    );
  }
}

class _CupertinoSlideRoute<T> extends PageRoute<T>
    with CupertinoRouteTransitionMixin<T> {
  final WidgetBuilder builder;
  final Duration customDuration;
  final Duration customReverseDuration;

  _CupertinoSlideRoute({
    required this.builder,
    required RouteSettings super.settings,
    required Duration duration,
    required Duration reverseDuration,
  })  : customDuration = duration,
        customReverseDuration = reverseDuration;

  @override
  String? get title => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => customDuration;

  @override
  Duration get reverseTransitionDuration => customReverseDuration;

  @override
  Widget buildContent(BuildContext context) => RepaintBoundary(child: builder(context));
}
