import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../data/models/app_theme_pack.dart';
import '../../../shared/widgets/theme_reveal_overlay.dart';

/// Full-bleed app-wide cultural & lifestyle theme wallpaper backdrop.
///
/// Harmonizes each Cambodian cultural artwork with both Dark Mode and Light Mode:
/// - **Framing**: Keeps the top header artwork and bottom edge artwork richly
///   visible while gently calming the central scrolling feed with a theme-tinted
///   studio veil so job cards, search bars, and typography always feel naturally
///   seated and effortlessly readable.
/// - **Dark Mode Color Harmony**: Tints the dark obsidian veil toward each
///   theme's deep cultural tone (`pack.accentDeepColor`) so warm themes like
///   Khmer Heritage, Pchum Ben, and Golden Land glow richly instead of turning
///   flat gray.
class HomeThemeBackdrop extends StatelessWidget {
  final AppThemePack pack;
  final Uint8List? wallpaperBytes;

  const HomeThemeBackdrop({
    super.key,
    required this.pack,
    this.wallpaperBytes,
  });

  Widget _buildImageLayer() {
    if (pack.hasLocalAsset) {
      return Image.asset(
        pack.assetPath!,
        fit: BoxFit.cover,
        cacheWidth: 720,
        gaplessPlayback: true,
      );
    }
    if (wallpaperBytes != null && wallpaperBytes!.isNotEmpty) {
      return Image.memory(
        wallpaperBytes!,
        fit: BoxFit.cover,
        cacheWidth: 720,
        gaplessPlayback: true,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: pack.gradientColors,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Widget layer;

    if (pack.isClassic) {
      layer = const SizedBox.shrink(key: ValueKey('classic_none'));
    } else if (pack.id == 'dots') {
      final dotBase = Theme.of(context).colorScheme.primary;
      layer = DecoratedBox(
        key: ValueKey('dots_${isDark}_${dotBase.toARGB32()}'),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0A111F) : const Color(0xFFF6F8FC),
        ),
        child: CustomPaint(
          painter: _HomeDotsBackdropPainter(
            dotColor: isDark
                ? Colors.white.withValues(alpha: 0.13)
                : const Color(0xFF334155).withValues(alpha: 0.14),
            accentDotColor: dotBase.withValues(alpha: isDark ? 0.26 : 0.20),
          ),
        ),
      );
    } else {
      final isLightArtInDarkMode = isDark && !pack.isDarkTheme;
      final isDarkArtInLightMode = !isDark && pack.isDarkTheme;

      // Theme-harmonized veil base:
      // - Dark Mode: deep obsidian gently warmed/cooled by pack.accentDeepColor
      // - Light Mode: crisp luminous ivory/sky tint matching the theme palette
      final darkHarmonized = Color.lerp(
        const Color(0xFF090E1A),
        pack.accentDeepColor,
        pack.isDarkTheme ? 0.16 : 0.22,
      )!;
      final lightHarmonized = isDarkArtInLightMode
          ? const Color(0xFFF6F3EC)
          : pack.surfaceTintColor;
      final scrimBase = isDark ? darkHarmonized : lightHarmonized;

      final List<Color> scrimColors;
      final List<double> scrimStops;
      if (isLightArtInDarkMode) {
        // Rich dark heritage framing: crisp dark top for status bar + visible
        // temple/kbach glow, calm deep-tinted center for cards, soft art footer.
        scrimStops = const [0.0, 0.15, 0.34, 0.78, 1.0];
        scrimColors = [
          scrimBase.withValues(alpha: 0.56),
          scrimBase.withValues(alpha: 0.44),
          scrimBase.withValues(alpha: 0.84),
          scrimBase.withValues(alpha: 0.82),
          scrimBase.withValues(alpha: 0.56),
        ];
      } else if (isDark) {
        // Dark Mode + Dark cultural art (Golden Land)
        scrimStops = const [0.0, 0.16, 0.36, 0.78, 1.0];
        scrimColors = [
          scrimBase.withValues(alpha: 0.34),
          scrimBase.withValues(alpha: 0.26),
          scrimBase.withValues(alpha: 0.74),
          scrimBase.withValues(alpha: 0.72),
          scrimBase.withValues(alpha: 0.36),
        ];
      } else if (isDarkArtInLightMode) {
        // Light Mode + Dark cultural art (Golden Land)
        scrimStops = const [0.0, 0.18, 0.36, 0.80, 1.0];
        scrimColors = [
          scrimBase.withValues(alpha: 0.62),
          scrimBase.withValues(alpha: 0.68),
          scrimBase.withValues(alpha: 0.88),
          scrimBase.withValues(alpha: 0.86),
          scrimBase.withValues(alpha: 0.64),
        ];
      } else {
        // Light Mode + Light cultural art (Khmer Heritage, Bon Om Touk, etc.):
        // Vibrant cultural art frames top & bottom; calm luminous center lets
        // white cards, chips, and iOS typography breathe effortlessly.
        scrimStops = const [0.0, 0.16, 0.34, 0.80, 1.0];
        scrimColors = [
          scrimBase.withValues(alpha: 0.36),
          scrimBase.withValues(alpha: 0.24),
          scrimBase.withValues(alpha: 0.84),
          scrimBase.withValues(alpha: 0.80),
          scrimBase.withValues(alpha: 0.32),
        ];
      }

      Widget artwork = _buildImageLayer();
      if (isLightArtInDarkMode) {
        artwork = ColorFiltered(
          colorFilter: ColorFilter.mode(
            darkHarmonized.withValues(alpha: 0.32),
            BlendMode.multiply,
          ),
          child: artwork,
        );
      }

      layer = Stack(
        key: ValueKey(
          '${pack.id}_${pack.assetPath ?? ''}_${wallpaperBytes?.length ?? 0}_$isDark',
        ),
        fit: StackFit.expand,
        children: [
          artwork,
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: scrimStops,
                colors: scrimColors,
              ),
            ),
          ),
        ],
      );
    }

    final isRevealing = ThemeRevealOverlay.isRevealing(context);
    return Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedSwitcher(
            duration: isRevealing
                ? Duration.zero
                : const Duration(milliseconds: 460),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              final zoom = Tween<double>(begin: 1.025, end: 1.0).animate(
                CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutCubic,
                ),
              );
              return FadeTransition(
                opacity: animation,
                child: ScaleTransition(scale: zoom, child: child),
              );
            },
            layoutBuilder: (currentChild, previousChildren) => Stack(
              fit: StackFit.expand,
              children: [
                ...previousChildren,
                ?currentChild,
              ],
            ),
            child: layer,
          ),
        ),
      ),
    );
  }
}

class _HomeDotsBackdropPainter extends CustomPainter {
  final Color dotColor;
  final Color accentDotColor;

  const _HomeDotsBackdropPainter({
    required this.dotColor,
    required this.accentDotColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final basePaint = Paint()..color = dotColor;
    final accentPaint = Paint()..color = accentDotColor;
    const step = 20.0;
    int row = 0;
    for (double y = 10; y < size.height; y += step, row++) {
      int col = 0;
      for (double x = 10; x < size.width; x += step, col++) {
        final isAccent = (row + col) % 5 == 0;
        canvas.drawCircle(
          Offset(x, y),
          isAccent ? 2.0 : 1.4,
          isAccent ? accentPaint : basePaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HomeDotsBackdropPainter oldDelegate) =>
      oldDelegate.dotColor != dotColor ||
      oldDelegate.accentDotColor != accentDotColor;
}
