import 'package:flutter/widgets.dart';

/// Inherited scope broadcasting whether the floating bottom navigation bar
/// is currently visible so overlays (like `ScrollToTopButton`) can smoothly
/// adjust their vertical position in sync.
class NavBarVisibilityScope extends InheritedWidget {
  final bool isVisible;

  const NavBarVisibilityScope({
    super.key,
    required this.isVisible,
    required super.child,
  });

  static bool isVisibleOf(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<NavBarVisibilityScope>();
    return scope?.isVisible ?? true;
  }

  @override
  bool updateShouldNotify(NavBarVisibilityScope oldWidget) =>
      isVisible != oldWidget.isVisible;
}
