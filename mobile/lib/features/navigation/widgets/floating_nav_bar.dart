import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';

/// Fluid iPhone-style floating navigation dock:
/// Left 4-tab capsule (`Home`, `Search`, `Matches`, `Saved`) with a 60/120fps
/// spring-damped Top-Lamp Spotlight Beam ("ពិល") that glides smoothly in the
/// active Accent Color, paired with the detached circular `Profile` button on
/// the right (with its own matching soft spotlight beam when active).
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

class _FloatingNavBarState extends State<FloatingNavBar>
    with SingleTickerProviderStateMixin {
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

  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;
  double _beamPos = 0.0;
  double _beamVelocity = 0.0;
  bool _isDraggingDock = false;

  @override
  void initState() {
    super.initState();
    _beamPos = _targetPrimaryPos();
    _ticker = createTicker(_onTick);
  }

  double _targetPrimaryPos() {
    final raw = (widget.pagePosition ?? widget.currentIndex.toDouble());
    return raw.clamp(0.0, (_tabs.length - 1).toDouble());
  }

  @override
  void didUpdateWidget(covariant FloatingNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = _targetPrimaryPos();
    if ((target - _beamPos).abs() > 0.001 || _beamVelocity.abs() > 0.001) {
      if (!_ticker.isActive) {
        _lastElapsed = Duration.zero;
        _ticker.start();
      }
    }
  }

  void _onTick(Duration elapsed) {
    final dt = _lastElapsed == Duration.zero
        ? 1 / 60.0
        : ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.001, 0.04);
    _lastElapsed = elapsed;

    final target = _targetPrimaryPos();
    const stiffness = 210.0;
    const damping = 24.0;
    final force = (target - _beamPos) * stiffness;
    final accel = force - (_beamVelocity * damping);
    _beamVelocity += accel * dt;
    _beamPos += _beamVelocity * dt;

    if ((target - _beamPos).abs() < 0.0015 && _beamVelocity.abs() < 0.004) {
      _beamPos = target;
      _beamVelocity = 0.0;
      _ticker.stop();
    }

    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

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
    final p = context.palette;
    final l10n = context.l10n;
    final tabLabels = [
      l10n.navHome,
      l10n.navSearch,
      l10n.navMatches,
      l10n.navSaved,
    ];

    final pos = (widget.pagePosition ?? widget.currentIndex.toDouble())
        .clamp(0.0, _tabs.length.toDouble());
    final profileProgress = (pos - (_tabs.length - 1)).clamp(0.0, 1.0);
    final primaryBeamOpacity = (1.0 - profileProgress).clamp(0.0, 1.0);

    final bottomSafe = MediaQuery.of(context).padding.bottom;
    final dockBottomPadding =
        bottomSafe > 0 ? (bottomSafe - 16.0).clamp(14.0, 22.0) : 12.0;

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.90,
      maxScaleFactor: 1.05,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, dockBottomPadding),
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
                  // Left 4-tab floating capsule: Home, Search, Matches, Saved
                  Expanded(
                    child: SnowCapOverlay(
                      borderRadius: 34,
                      thickness: 4.2,
                      horizontalInset: 24,
                      seed: 97,
                      child: Container(
                        height: 66,
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(34),
                        border: Border.all(color: p.border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black
                                .withValues(alpha: p.isDark ? 0.44 : 0.09),
                            blurRadius: 26,
                            offset: const Offset(0, 9),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(33),
                        child: Stack(
                          children: [
                            // Continuous spring-driven Top-Lamp Spotlight Beam ("ពិល")
                            Positioned.fill(
                              child: IgnorePointer(
                                child: RepaintBoundary(
                                  child: Opacity(
                                    opacity: primaryBeamOpacity,
                                    child: CustomPaint(
                                      painter: _NavSpotlightPainter(
                                        tabCount: _tabs.length,
                                        beamPos: _beamPos,
                                        velocity: _beamVelocity,
                                        accentColor: p.accent,
                                        isDark: p.isDark,
                                        isDragging: _isDraggingDock,
                                        intensity: 1.0,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Row(
                                children: List.generate(_tabs.length, (i) {
                                  final item = _tabs[i];
                                  final isSelected = widget.currentIndex == i;
                                  return Expanded(
                                    child: _NavDockItem(
                                      icon: item.icon,
                                      activeIcon: item.activeIcon,
                                      label: tabLabels[i],
                                      isSelected: isSelected,
                                      badgeCount: i == 3 ? widget.savedCount : 0,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        widget.onSelect(i);
                                      },
                                    ),
                                  );
                                }),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Detached circular Profile button on the right (original layout)
                  Semantics(
                    button: true,
                    label: l10n.navProfile,
                    child: PressScale(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onSelect(_tabs.length);
                      },
                      pressedScale: 0.92,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(
                          end: widget.currentIndex == _tabs.length ? 1.0 : 0.0,
                        ),
                        duration: const Duration(milliseconds: 360),
                        curve: const Cubic(0.22, 1.0, 0.36, 1.0),
                        builder: (context, t, _) {
                          final selected = t > 0.5;
                          final fg = Color.lerp(p.textSecondary, p.accent, t)!;
                          final borderCol = Color.lerp(
                            p.border,
                            p.accent.withValues(alpha: 0.48),
                            t,
                          )!;
                          return Transform.scale(
                            scale: 1.0 + (t * 0.05),
                            child: SnowCapOverlay(
                              borderRadius: 33,
                              thickness: 3.4,
                              horizontalInset: 18,
                              seed: 109,
                              child: Container(
                                width: 66,
                                height: 66,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: p.surface,
                                border: Border.all(color: borderCol),
                                boxShadow: [
                                  BoxShadow(
                                    color: (selected ? p.accent : Colors.black)
                                        .withValues(
                                      alpha: selected
                                          ? (p.isDark ? 0.34 : 0.18)
                                          : (p.isDark ? 0.44 : 0.09),
                                    ),
                                    blurRadius: 22,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    if (t > 0.01)
                                      Positioned.fill(
                                        child: CustomPaint(
                                          painter: _NavSpotlightPainter(
                                            tabCount: 1,
                                            beamPos: 0,
                                            velocity: 0,
                                            accentColor: p.accent,
                                            isDark: p.isDark,
                                            isDragging: false,
                                            intensity: t,
                                          ),
                                        ),
                                      ),
                                    Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Transform.translate(
                                          offset: Offset(0, -1.2 * t),
                                          child: Transform.scale(
                                            scale: 1.04 +
                                                (0.10 *
                                                    (1 - (2 * t - 1).abs())),
                                            child: Icon(
                                              selected
                                                  ? Icons.person_rounded
                                                  : Icons.person_outline_rounded,
                                              size: 22.5,
                                              color: fg,
                                            ),
                                          ),
                                        ),
                                        _AnimatedNavLabel(
                                          label: l10n.navProfile,
                                          progress: t,
                                          color: fg,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Paints the glowing top lamp pill + soft volumetric flashlight cone gliding
/// continuously with spring velocity skew & stretch in the active Accent Color.
class _NavSpotlightPainter extends CustomPainter {
  final int tabCount;
  final double beamPos;
  final double velocity;
  final Color accentColor;
  final bool isDark;
  final bool isDragging;
  final double intensity;

  _NavSpotlightPainter({
    required this.tabCount,
    required this.beamPos,
    required this.velocity,
    required this.accentColor,
    required this.isDark,
    required this.isDragging,
    required this.intensity,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (intensity <= 0.01 ||
        size.width <= 0 ||
        size.height <= 0 ||
        tabCount <= 0) {
      return;
    }

    final horizontalInset = tabCount > 1 ? 6.0 : 0.0;
    final usableWidth = math.max(1.0, size.width - horizontalInset * 2);
    final slotWidth = usableWidth / tabCount;
    final centerX = horizontalInset + (beamPos + 0.5) * slotWidth;
    final h = size.height;

    final speed = velocity.abs().clamp(0.0, 12.0);
    final stretch = 1.0 + (speed * 0.032) + (isDragging ? 0.10 : 0.0);
    final trailLag = (-velocity * 1.4).clamp(-14.0, 14.0);

    final lampWidth = tabCount == 1
        ? 30.0
        : ((slotWidth * 0.52) * stretch).clamp(26.0, slotWidth * 0.85);
    final lampLeft = centerX - lampWidth / 2;
    final lampRight = centerX + lampWidth / 2;
    const lampHeight = 4.4;

    final bottomHalf = tabCount == 1
        ? size.width * 0.44
        : ((slotWidth * 0.48) * (1.0 + speed * 0.018))
            .clamp(lampWidth * 0.65, slotWidth * 0.60);
    final bottomCenterX = centerX + trailLag;

    final brightCore =
        Color.lerp(accentColor, Colors.white, isDark ? 0.36 : 0.16)!;
    final boost = (isDragging ? 1.15 : 1.0) * intensity;

    // 1. Soft wide atmospheric outer spotlight cone
    final outerCone = Path()
      ..moveTo(lampLeft + 1, lampHeight - 0.5)
      ..lineTo(lampRight - 1, lampHeight - 0.5)
      ..lineTo(bottomCenterX + bottomHalf, h + 2)
      ..lineTo(bottomCenterX - bottomHalf, h + 2)
      ..close();

    final outerPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          brightCore.withValues(
            alpha: ((isDark ? 0.44 : 0.28) * boost).clamp(0.0, 0.72),
          ),
          accentColor.withValues(
            alpha: ((isDark ? 0.20 : 0.12) * boost).clamp(0.0, 0.45),
          ),
          accentColor.withValues(alpha: (isDark ? 0.04 : 0.02) * intensity),
          accentColor.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.45, 0.82, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, size.width, h))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5);
    canvas.drawPath(outerCone, outerPaint);

    // 2. Narrower luminous inner beam ray
    final innerHalf = bottomHalf * 0.58;
    final innerCone = Path()
      ..moveTo(lampLeft + lampWidth * 0.18, lampHeight)
      ..lineTo(lampRight - lampWidth * 0.18, lampHeight)
      ..lineTo(bottomCenterX + innerHalf, h)
      ..lineTo(bottomCenterX - innerHalf, h)
      ..close();

    final innerPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: (isDark ? 0.32 : 0.22) * intensity),
          brightCore.withValues(alpha: (isDark ? 0.14 : 0.08) * intensity),
          accentColor.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.50, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, size.width, h))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
    canvas.drawPath(innerCone, innerPaint);

    // 3. Soft bloom halo directly beneath the glowing lamp bar
    final glowRect = Rect.fromCenter(
      center: Offset(centerX, lampHeight + 4),
      width: lampWidth * 1.55,
      height: 18,
    );
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          brightCore.withValues(alpha: (isDark ? 0.62 : 0.38) * intensity),
          accentColor.withValues(alpha: 0.0),
        ],
      ).createShader(glowRect)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawOval(glowRect, glowPaint);

    // 4. Crisp glowing top lamp bar
    final lampRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(lampLeft, 0, lampWidth, lampHeight),
      bottomLeft: const Radius.circular(6),
      bottomRight: const Radius.circular(6),
      topLeft: const Radius.circular(2),
      topRight: const Radius.circular(2),
    );
    final lampPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          accentColor.withValues(alpha: 0.85 * intensity),
          Color.lerp(accentColor, Colors.white, 0.55)!
              .withValues(alpha: intensity),
          accentColor.withValues(alpha: 0.85 * intensity),
        ],
      ).createShader(lampRect.outerRect);
    canvas.drawRRect(lampRect, lampPaint);
  }

  @override
  bool shouldRepaint(covariant _NavSpotlightPainter oldDelegate) {
    return oldDelegate.beamPos != beamPos ||
        oldDelegate.velocity != velocity ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.isDark != isDark ||
        oldDelegate.isDragging != isDragging ||
        oldDelegate.intensity != intensity;
  }
}

class _NavDockItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool isSelected;
  final int badgeCount;
  final VoidCallback onTap;

  const _NavDockItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.isSelected,
    this.badgeCount = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: isSelected ? 1.0 : 0.0),
          duration: const Duration(milliseconds: 360),
          curve: const Cubic(0.22, 1.0, 0.36, 1.0),
          builder: (context, t, _) {
            final color = Color.lerp(p.textSecondary, p.accent, t)!;
            final midBounce = 1.0 - (2.0 * t - 1.0).abs();
            final iconScale = 1.04 + (0.10 * midBounce);
            final liftY = -1.2 * t;

            return Center(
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
                          Icon(
                            t > 0.5 ? activeIcon : icon,
                            size: 22.5,
                            color: color,
                          ),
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
                                child: Text(
                                  badgeCount > 9 ? '9+' : '$badgeCount',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  _AnimatedNavLabel(
                    label: label,
                    progress: t,
                    color: color,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Dynamic letter-transform reveal for the active navigation tab label:
/// glides upward, scales in smoothly, tightens letter-spacing, and wipes open
/// when selected; collapses smoothly to 0 height when unselected.
class _AnimatedNavLabel extends StatelessWidget {
  final String label;
  final double progress;
  final Color color;

  const _AnimatedNavLabel({
    required this.label,
    required this.progress,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0.005) return const SizedBox.shrink();

    final opacity = ((p - 0.14) / 0.86).clamp(0.0, 1.0);
    final letterSpacing = (1.0 - p) * 2.4;

    return ClipRect(
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: p,
        widthFactor: (0.35 + 0.65 * p).clamp(0.0, 1.0),
        child: Opacity(
          opacity: opacity,
          child: Transform.translate(
            offset: Offset(0, (1.0 - p) * 9.0),
            child: Transform.scale(
              scale: 0.72 + (0.28 * p),
              child: Padding(
                padding: const EdgeInsets.only(top: 2.5),
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: letterSpacing,
                    color: color,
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
