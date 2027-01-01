import 'package:flutter/material.dart';

import 'setup_action_button.dart';

/// Floating pill-shaped bottom action dock modeled after the Home screen's
/// `FloatingNavBar`: a `66px` rounded-capsule (`radius: 34`) solid surface
/// floating over a soft bottom fade with ambient elevation shadow.
class SetupFloatingDock extends StatelessWidget {
  final String label;
  final IconData? trailingIcon;
  final bool isLoading;
  final VoidCallback? onPressed;

  const SetupFloatingDock({
    super.key,
    required this.label,
    this.trailingIcon,
    this.isLoading = false,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scaffoldBg = isDark
        ? const Color(0xFF0A111E)
        : const Color(0xFFF4F7FB);
    final surface = isDark ? const Color(0xFF141E30) : Colors.white;
    final border = isDark ? const Color(0xFF22304A) : const Color(0xFFE6EDF6);

    final bottomSafe = MediaQuery.of(context).padding.bottom;
    final dockBottomPadding = bottomSafe > 0
        ? (bottomSafe - 16.0).clamp(14.0, 22.0)
        : 16.0;

    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        // Soft bottom fade so scrolled content melts cleanly under the floating dock
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.55, 1.0],
                  colors: [
                    scaffoldBg.withValues(alpha: 0.0),
                    scaffoldBg.withValues(alpha: 0.88),
                    scaffoldBg,
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 22, 16, dockBottomPadding),
          child: Container(
            height: 66,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(34),
              border: Border.all(color: border, width: 1.0),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.44 : 0.09),
                  blurRadius: 26,
                  offset: const Offset(0, 9),
                ),
              ],
            ),
            child: SetupActionButton(
              label: label,
              trailingIcon: trailingIcon,
              isLoading: isLoading,
              onPressed: onPressed,
              borderRadius: 28,
              height: 52,
              showShadow: false,
            ),
          ),
        ),
      ],
    );
  }
}
