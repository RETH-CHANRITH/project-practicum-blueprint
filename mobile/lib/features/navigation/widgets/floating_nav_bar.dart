import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/press_scale.dart';

/// Fluid iPhone-style floating navigation dock:
/// Left pill capsule (`Home`, `Search`, `Matches`, `Saved`) with continuous
/// 1:1 finger-tracking indicator pill, elastic stretch/pop while sliding,
/// and smooth per-icon color/scale interpolation, paired with a detached
/// circular `Profile` button on the right.
class FloatingNavBar extends StatefulWidget {
  final int currentIndex;
  final double? pagePosition;
  final ValueChanged<int> onSelect;
  final int savedCount;

  const FloatingNavBar({
    super.key,
    required this.currentIndex,
    this.pagePosition,
    required this.onSelect,
    this.savedCount = 0,
  });

  @override
  State<FloatingNavBar> createState() => _FloatingNavBarState();
}

class _FloatingNavBarState extends State<FloatingNavBar> {
  bool _isDraggingDock = false;

  static const _tabs = [
    (
      label: 'Home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    (
      label: 'Search',
      icon: Icons.search_rounded,
      activeIcon: Icons.search_rounded,
    ),
    (
      label: 'Matches',
      icon: Icons.auto_awesome_outlined,
      activeIcon: Icons.auto_awesome_rounded,
    ),
    (
      label: 'Saved',
      icon: Icons.favorite_border_rounded,
      activeIcon: Icons.favorite_rounded,
    ),
  ];

  void _handleDockSwipe(double localX, double totalWidth) {
    if (totalWidth <= 0) return;
    final capsuleWidth = (totalWidth - 76.0).clamp(1.0, totalWidth);
    final int targetIndex;
    if (localX >= capsuleWidth) {
      targetIndex = _tabs.length;
    } else {
      final ratio = (localX / capsuleWidth).clamp(0.0, 0.999);
      targetIndex = (ratio * _tabs.length).floor();
    }
    if (targetIndex != widget.currentIndex) {
      HapticFeedback.selectionClick();
      widget.onSelect(targetIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pos = (widget.pagePosition ?? widget.currentIndex.toDouble())
        .clamp(0.0, _tabs.length.toDouble());
    final clampedPrimary = pos.clamp(0.0, (_tabs.length - 1).toDouble());
    final alignX = -1.0 + (2.0 * clampedPrimary / (_tabs.length - 1));

    // Fractional velocity/in-betweenness (peaks at 0.5 between two tabs) for fluid iPhone stretch
    final fractional = (clampedPrimary - clampedPrimary.floorToDouble());
    final midTransition = 1.0 - (2.0 * (fractional - 0.5).abs());
    final pillScaleX = 1.0 + (midTransition * 0.14) + (_isDraggingDock ? 0.05 : 0.0);
    final pillScaleY = 1.0 + (_isDraggingDock ? 0.06 : 0.0) - (midTransition * 0.03);

    // Smooth cross-fade from Saved (3.0) -> Profile (4.0)
    final p = context.palette;
    final l10n = context.l10n;
    final tabLabels = [
      l10n.navHome,
      l10n.navSearch,
      l10n.navMatches,
      l10n.navSaved,
    ];
    final activePillBg = p.accent.withValues(alpha: p.isDark ? 0.22 : 0.12);
    final profileProgress = (pos - (_tabs.length - 1)).clamp(0.0, 1.0);
    final primaryPillOpacity = (1.0 - profileProgress).clamp(0.0, 1.0);
    final profileActive = profileProgress > 0.5;
    final profileColor = Color.lerp(
      p.textSecondary,
      p.accent,
      profileProgress,
    )!;
    final profileBg = Color.lerp(
      p.surface,
      activePillBg,
      profileProgress,
    )!;
    final profileBorder = Color.lerp(
      p.border,
      p.accent.withValues(alpha: 0.40),
      profileProgress,
    )!;

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.90,
      maxScaleFactor: 1.05,
      child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: (details) {
                setState(() => _isDraggingDock = true);
                _handleDockSwipe(details.localPosition.dx, constraints.maxWidth);
              },
              onHorizontalDragUpdate: (details) => _handleDockSwipe(
                details.localPosition.dx,
                constraints.maxWidth,
              ),
              onHorizontalDragEnd: (_) =>
                  setState(() => _isDraggingDock = false),
              onHorizontalDragCancel: () =>
                  setState(() => _isDraggingDock = false),
              child: Row(
                children: [
                  // Main floating capsule: Home, Search, Matches, Saved
                  Expanded(
                    child: Container(
                      height: 66,
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(34),
                        border: Border.all(color: p.border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black
                                .withValues(alpha: p.isDark ? 0.38 : 0.08),
                            blurRadius: 24,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Stack(
                        children: [
                          // Fluid iPhone-style active pill (1:1 tracking + elastic stretch)
                          Opacity(
                            opacity: primaryPillOpacity,
                            child: Align(
                              alignment: Alignment(alignX, 0),
                              child: FractionallySizedBox(
                                widthFactor: 1 / _tabs.length,
                                heightFactor: 1,
                                child: Transform(
                                  alignment: Alignment.center,
                                  transform: Matrix4.diagonal3Values(
                                    pillScaleX,
                                    pillScaleY,
                                    1.0,
                                  ),
                                  child: AnimatedContainer(
                                    duration:
                                        const Duration(milliseconds: 140),
                                    curve: Curves.easeOutCubic,
                                    decoration: BoxDecoration(
                                      color: activePillBg,
                                      borderRadius: BorderRadius.circular(28),
                                      boxShadow: _isDraggingDock
                                          ? [
                                              BoxShadow(
                                                color: p.accent
                                                    .withValues(alpha: 0.18),
                                                blurRadius: 12,
                                                offset: const Offset(0, 3),
                                              ),
                                            ]
                                          : const [],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          // Interactive icon + label tabs with smooth 1:1 focus interpolation
                          Row(
                            children: List.generate(_tabs.length, (i) {
                              final item = _tabs[i];
                              final focus =
                                  (1.0 - (pos - i).abs()).clamp(0.0, 1.0);
                              return Expanded(
                                child: _NavDockItem(
                                  icon: focus > 0.5
                                      ? item.activeIcon
                                      : item.icon,
                                  label: tabLabels[i],
                                  focus: focus,
                                  badgeCount: i == 3 ? widget.savedCount : 0,
                                  onTap: () => widget.onSelect(i),
                                ),
                              );
                            }),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Detached circular Profile button with smooth focus interpolation
                  PressScale(
                    onTap: () => widget.onSelect(_tabs.length),
                    pressedScale: 0.92,
                    child: Transform.scale(
                      scale: 1.0 + (profileProgress * 0.04),
                      child: Container(
                        width: 66,
                        height: 66,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: profileBg,
                          border: Border.all(color: profileBorder),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black
                                  .withValues(alpha: p.isDark ? 0.38 : 0.08),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Transform.scale(
                              scale: 1.0 + (profileProgress * 0.12),
                              child: Icon(
                                profileActive
                                    ? Icons.person_rounded
                                    : Icons.person_outline_rounded,
                                size: 22,
                                color: profileColor,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              l10n.navProfile,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption.copyWith(
                                fontSize: 10.5,
                                fontWeight: profileActive
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: profileColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
    );
  }
}

class _NavDockItem extends StatelessWidget {
  final IconData icon;
  final String label;

  /// Smooth focus level in `[0.0, 1.0]` driven 1:1 by live `PageView` position.
  final double focus;
  final int badgeCount;
  final VoidCallback onTap;

  const _NavDockItem({
    required this.icon,
    required this.label,
    required this.focus,
    this.badgeCount = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = Color.lerp(p.textSecondary, p.accent, focus)!;
    final iconScale = 1.0 + (focus * 0.12);
    final liftY = -1.5 * focus;

    return PressScale(
      onTap: onTap,
      pressedScale: 0.92,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Transform.translate(
              offset: Offset(0, liftY),
              child: Transform.scale(
                scale: iconScale,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(icon, size: 22, color: color),
                    if (badgeCount > 0)
                      Positioned(
                        right: -7,
                        top: -4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 15,
                            minHeight: 15,
                          ),
                          decoration: BoxDecoration(
                            color: p.accent,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: p.surface,
                              width: 1.5,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            badgeCount > 9 ? '9+' : '$badgeCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              height: 1.0,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(
                fontSize: 10.5,
                fontWeight: focus > 0.5 ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
