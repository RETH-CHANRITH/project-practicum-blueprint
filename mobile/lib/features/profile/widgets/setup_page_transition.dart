import 'package:flutter/material.dart';

/// Wraps a wizard page so it cross-fades, slides slightly (parallax) and
/// scales while the surrounding [PageController] moves between steps.
class SetupPageTransition extends StatelessWidget {
  final PageController controller;
  final int index;
  final Widget child;

  const SetupPageTransition({
    super.key,
    required this.controller,
    required this.index,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, child) {
        double page = index.toDouble();
        if (controller.hasClients &&
            controller.position.haveDimensions &&
            controller.page != null) {
          page = controller.page!;
        }
        final delta = (index - page).clamp(-1.0, 1.0);
        final distance = delta.abs();
        final eased = Curves.easeOut.transform(1 - distance);

        return Opacity(
          opacity: eased,
          child: Transform.translate(
            offset: Offset(delta * 36, 0),
            child: Transform.scale(
              scale: 1 - 0.05 * distance,
              child: child,
            ),
          ),
        );
      },
    );
  }
}
