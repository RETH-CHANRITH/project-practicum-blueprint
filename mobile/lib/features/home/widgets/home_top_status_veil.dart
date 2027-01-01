import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/models/season_atmosphere_mode.dart';
import '../../profile/providers/preferences_provider.dart';

/// Seamless scroll-proportional top mist ("ព្រិល") veil behind the iOS/Android
/// status bar on HomeScreen. Eliminates the hard horizontal SafeArea cut line
/// so scrolled job cards melt softly underneath the status bar just like
/// Explore Jobs & AI Recommendations — driven directly by [scrollController]
/// at 60/120fps without rebuilding HomeScreen.
class HomeTopStatusVeil extends StatelessWidget {
  final ScrollController scrollController;
  final double fadeStartOffset;

  const HomeTopStatusVeil({
    super.key,
    required this.scrollController,
    this.fadeStartOffset = 0.0,
  });

  Color _resolveVeilColor(BuildContext context, AppThemePalette p) {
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

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final topInset = MediaQuery.of(context).padding.top;
    final veilColor = _resolveVeilColor(context, p);

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: topInset + 58,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: scrollController,
          builder: (_, _) {
            final offset = scrollController.positions.length == 1
                ? scrollController.positions.first.pixels
                : 0.0;
            final raw = ((offset - fadeStartOffset) / 44.0).clamp(0.0, 1.0);
            final opacity = Curves.easeOutCubic.transform(raw);
            if (opacity <= 0.005) return const SizedBox.shrink();

            return Opacity(
              opacity: opacity,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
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
            );
          },
        ),
      ),
    );
  }
}
