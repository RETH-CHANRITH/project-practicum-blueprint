import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/app_theme_colors.dart';
import '../../features/profile/providers/preferences_provider.dart';
import '../models/season_atmosphere_mode.dart';
import 'press_scale.dart';
import 'season_atmosphere_overlay.dart';
import 'snow_cap_overlay.dart';

/// Clean solid floating top navigation bar (no glass blur) driven directly by
/// [scrollController] at 60/120fps without rebuilding the parent screen:
/// - Left circular Back button (`p.surface` + `p.border`)
/// - Center rounded title pill (`p.surface` + `p.border`) that dynamically
///   cross-fades to [scrolledTitle] once scrolled past the header card, and
///   smoothly scrolls back to top when tapped
/// - Optional right circular action button (e.g. Save heart)
/// - Continuous scroll-proportional top veil matching the active season sky
///   so cards glide smoothly underneath with zero hard horizontal cutoff line
class FloatingGlassTopBar extends StatelessWidget {
  final String title;
  final Widget? titleLeading;
  final String? scrolledTitle;
  final double titleSwapOffset;
  final ScrollController? scrollController;
  final VoidCallback? onBack;
  final Widget Function(double progress)? trailingBuilder;
  final Widget? trailing;

  const FloatingGlassTopBar({
    super.key,
    required this.title,
    this.titleLeading,
    this.scrolledTitle,
    this.titleSwapOffset = 120.0,
    this.scrollController,
    this.onBack,
    this.trailingBuilder,
    this.trailing,
  });

  /// Recommended top content padding inside the scroll view beneath this bar
  /// so initial cards rest cleanly below the floating pills.
  static double contentTopPadding(BuildContext context) {
    return MediaQuery.of(context).padding.top + 68.0;
  }

  double _currentOffset() {
    final c = scrollController;
    if (c == null || c.positions.length != 1) return 0.0;
    return c.positions.first.pixels.clamp(0.0, double.infinity);
  }

  Color _resolveVeilBaseColor(BuildContext context, AppThemePalette p) {
    try {
      final prefs = context.watch<PreferencesProvider>();
      if (prefs.hasActiveCulturalTheme) {
        if (p.isDark) {
          return Color.lerp(
            p.background,
            prefs.activeThemePack.accentDeepColor,
            0.18,
          )!;
        }
        return prefs.activeThemePack.isDarkTheme
            ? const Color(0xFFF6F3EC)
            : prefs.activeThemePack.surfaceTintColor;
      }
      if (!p.isDark && prefs.effectiveSeasonMode == SeasonAtmosphereMode.snow) {
        return const Color(0xFFCEE1F5);
      }
    } catch (_) {}
    return p.background;
  }

  void _scrollToTop() {
    final c = scrollController;
    if (c == null || c.positions.length != 1) return;
    if (c.positions.first.pixels <= 2.0) return;
    c.animateTo(
      0.0,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final topInset = MediaQuery.of(context).padding.top;
    final veilColor = _resolveVeilBaseColor(context, p);

    Widget buildBar(double offset) {
      final rawProgress = (offset / 44.0).clamp(0.0, 1.0);
      final progress = Curves.easeOutCubic.transform(rawProgress);
      final showScrolledTitle = scrolledTitle != null &&
          scrolledTitle!.trim().isNotEmpty &&
          offset > titleSwapOffset;
      final activeTitle = showScrolledTitle ? scrolledTitle!.trim() : title;
      final hasBack = onBack != null;
      final rightWidget = trailingBuilder != null
          ? trailingBuilder!(progress)
          : trailing;

      return Stack(
        children: [
          // Continuous scroll-proportional top veil behind status bar & pills
          // so cards melt smoothly beneath with zero hard knife edge
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: topInset + 66,
            child: IgnorePointer(
              child: Opacity(
                opacity: progress,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.56, 1.0],
                      colors: [
                        veilColor.withValues(alpha: 0.96),
                        veilColor.withValues(alpha: 0.72),
                        veilColor.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
              child: Row(
                children: [
                  if (hasBack)
                    PressScale(
                      onTap: onBack,
                      pressedScale: 0.92,
                      child: FloatingGlassCircle(
                        elevationProgress: progress,
                        child: Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 18,
                          color: p.textPrimary,
                        ),
                      ),
                    )
                  else if (rightWidget != null)
                    const SizedBox(width: 44, height: 44),
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: hasBack || rightWidget != null ? 10 : 0,
                        ),
                        child: PressScale(
                          onTap: offset > 20 ? _scrollToTop : null,
                          pressedScale: 0.96,
                          child: _ScrollAwareSnowCap(
                            progress: progress,
                            seed: title.hashCode & 0x7FFF,
                            child: FloatingGlassCapsule(
                              elevationProgress: progress,
                              padding: EdgeInsets.symmetric(
                                horizontal: titleLeading != null ? 14 : 18,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (titleLeading != null) ...[
                                    titleLeading!,
                                    const SizedBox(width: 8),
                                  ],
                                  Flexible(
                                    child: AnimatedSwitcher(
                                      duration:
                                          const Duration(milliseconds: 280),
                                      reverseDuration:
                                          const Duration(milliseconds: 160),
                                      switchInCurve:
                                          const Cubic(0.22, 1.0, 0.36, 1.0),
                                      switchOutCurve: Curves.easeOutCubic,
                                      // Outgoing text is positioned so intrinsic width
                                      // snaps immediately to incoming text, letting
                                      // AnimatedSize morph the capsule smoothly both
                                      // expanding AND shrinking with zero lag.
                                      layoutBuilder:
                                          (currentChild, previousChildren) {
                                        return Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            for (final prev in previousChildren)
                                              Positioned.fill(
                                                child: Center(child: prev),
                                              ),
                                            ?currentChild,
                                          ],
                                        );
                                      },
                                      transitionBuilder: (child, anim) {
                                        final scale = Tween<double>(
                                          begin: 0.88,
                                          end: 1.0,
                                        ).animate(anim);
                                        return FadeTransition(
                                          opacity: anim,
                                          child: ScaleTransition(
                                            scale: scale,
                                            child: child,
                                          ),
                                        );
                                      },
                                      child: Text(
                                        activeTitle,
                                        key: ValueKey(activeTitle),
                                        maxLines: 1,
                                        softWrap: false,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTextStyles.h3.copyWith(
                                          fontSize: showScrolledTitle
                                              ? 14.2
                                              : (hasBack
                                                  ? 16.5 - (1.0 * progress)
                                                  : 20.5 - (4.5 * progress)),
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.35,
                                          color: p.textPrimary,
                                          shadows: SeasonAtmosphereOverlay
                                                      .hasCulturalTheme(
                                                          context) &&
                                                  progress < 0.45
                                              ? [
                                                  Shadow(
                                                    color: p.isDark
                                                        ? Colors.black
                                                            .withValues(
                                                              alpha: 0.55 *
                                                                  (1.0 -
                                                                      progress),
                                                            )
                                                        : Colors.white
                                                            .withValues(
                                                              alpha: 0.85 *
                                                                  (1.0 -
                                                                      progress),
                                                            ),
                                                    blurRadius: 8,
                                                  ),
                                                ]
                                              : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (rightWidget != null)
                    rightWidget
                  else if (hasBack)
                    const SizedBox(width: 44, height: 44),
                ],
              ),
            ),
          ),
        ],
      );
    }

    if (scrollController == null) {
      return buildBar(0.0);
    }
    return AnimatedBuilder(
      animation: scrollController!,
      builder: (_, _) => buildBar(_currentOffset()),
    );
  }
}

/// Clean solid circular floating button matching the app's surface & border system.
class FloatingGlassCircle extends StatelessWidget {
  final Widget child;
  final double size;
  final double elevationProgress;
  final Color? tintColor;
  final Color? borderTint;

  const FloatingGlassCircle({
    super.key,
    required this.child,
    this.size = 44,
    this.elevationProgress = 0.0,
    this.tintColor,
    this.borderTint,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = elevationProgress.clamp(0.0, 1.0);
    final fill = tintColor != null
        ? Color.alphaBlend(tintColor!, p.surface)
        : p.surface;

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill,
        border: Border.all(color: borderTint ?? p.border, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: p.isDark
                  ? (0.22 + 0.22 * t)
                  : (0.045 + 0.065 * t),
            ),
            blurRadius: 10.0 + 9.0 * t,
            offset: Offset(0, 3.0 + 2.5 * t),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Shows [SnowCapOverlay] only once the floating title pill has materialized
/// while scrolling (never leaves a floating snow edge over bare open text at top).
class _ScrollAwareSnowCap extends StatelessWidget {
  final double progress;
  final int seed;
  final Widget child;

  const _ScrollAwareSnowCap({
    required this.progress,
    required this.seed,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (progress < 0.35) return child;
    return SnowCapOverlay(
      borderRadius: 22,
      thickness: 3.6,
      horizontalInset: 14,
      seed: seed,
      child: child,
    );
  }
}

/// Clean solid pill-shaped floating title capsule matching the app's surface & border system.
/// At rest (`elevationProgress == 0`), sits open and borderless like native iOS typography;
/// as content scrolls underneath (`0 -> 1`), smoothly materializes into a crisp compact pill
/// that hugs its child's exact intrinsic width.
class FloatingGlassCapsule extends StatelessWidget {
  final Widget child;
  final double elevationProgress;
  final EdgeInsetsGeometry padding;

  const FloatingGlassCapsule({
    super.key,
    required this.child,
    this.elevationProgress = 0.0,
    this.padding = const EdgeInsets.symmetric(horizontal: 18),
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = elevationProgress.clamp(0.0, 1.0);

    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: p.surface.withValues(alpha: t),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: p.border.withValues(alpha: t),
          width: 1.0,
        ),
        boxShadow: t > 0.02
            ? [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: (p.isDark ? 0.40 : 0.095) * t,
                  ),
                  blurRadius: 16.0 * t,
                  offset: Offset(0, 4.5 * t),
                ),
              ]
            : const [],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 380),
          curve: const Cubic(0.22, 1.0, 0.36, 1.0),
          alignment: Alignment.center,
          child: Padding(
            padding: padding,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
