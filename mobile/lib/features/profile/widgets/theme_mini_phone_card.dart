import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';
import '../../../data/models/app_theme_pack.dart';
import '../../../shared/widgets/press_scale.dart';

/// ABA Mobile-inspired Mini-Phone preview card used inside the Appearance Studio
/// `Themes` tab. Features tactile spring press feedback (`PressScale`), subtle
/// active elevation scale, smooth 60fps download progress ring interpolation,
/// and spring pop-in transitions between cloud-download (`☁️↓`), progress, and
/// active checkmark (`✓`) states.
class ThemeMiniPhoneCard extends StatelessWidget {
  final AppThemePack pack;
  final bool isSelected;
  final bool isDownloaded;
  final bool isKhmer;
  final double? downloadProgress;
  final Uint8List? cachedWallpaper;
  final VoidCallback onTap;

  const ThemeMiniPhoneCard({
    super.key,
    required this.pack,
    required this.isSelected,
    required this.isDownloaded,
    required this.isKhmer,
    required this.onTap,
    this.downloadProgress,
    this.cachedWallpaper,
  });

  @override
  Widget build(BuildContext context) {
    final isDarkUi = Theme.of(context).brightness == Brightness.dark;
    final bezelColor = isDarkUi
        ? const Color(0xFF0E1624)
        : const Color(0xFF151E2E);
    final labelColor = isSelected
        ? pack.accentColor
        : (isDarkUi ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B));
    final isDownloading = downloadProgress != null;

    return PressScale(
      onTap: onTap,
      pressedScale: 0.94,
      child: SizedBox(
        width: 108,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedScale(
              scale: isSelected ? 1.03 : 0.985,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                width: 104,
                height: 164,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: bezelColor,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected
                        ? pack.accentColor
                        : (isDarkUi
                              ? const Color(0xFF263349)
                              : const Color(0xFFCBD5E1)),
                    width: isSelected ? 2.4 : 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isSelected
                          ? pack.accentColor.withValues(alpha: 0.32)
                          : Colors.black.withValues(
                              alpha: isDarkUi ? 0.28 : 0.10,
                            ),
                      blurRadius: isSelected ? 16 : 8,
                      offset: Offset(0, isSelected ? 6 : 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        switchInCurve: Curves.easeOutCubic,
                        layoutBuilder: (currentChild, previousChildren) =>
                            Stack(
                              fit: StackFit.expand,
                              children: [...previousChildren, ?currentChild],
                            ),
                        child: SizedBox.expand(
                          key: ValueKey(
                            '${pack.id}_${cachedWallpaper != null}',
                          ),
                          child: _MiniPhoneBackground(
                            pack: pack,
                            cachedWallpaper: cachedWallpaper,
                          ),
                        ),
                      ),
                      _MiniHomeUiOverlay(pack: pack),
                      Positioned(
                        top: 5,
                        right: 5,
                        child: _StatusBadge(
                          pack: pack,
                          isSelected: isSelected,
                          isDownloaded: isDownloaded,
                          isDownloading: isDownloading,
                          progress: downloadProgress,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              style: AppTextStyles.caption.copyWith(
                fontSize: 12.2,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: labelColor,
                letterSpacing: -0.1,
              ),
              child: Text(
                pack.localizedName(isKhmer: isKhmer),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniPhoneBackground extends StatelessWidget {
  final AppThemePack pack;
  final Uint8List? cachedWallpaper;

  const _MiniPhoneBackground({
    required this.pack,
    required this.cachedWallpaper,
  });

  @override
  Widget build(BuildContext context) {
    if (pack.hasLocalAsset) {
      return Image.asset(
        pack.assetPath!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
      );
    }

    if (cachedWallpaper != null && cachedWallpaper!.isNotEmpty) {
      return Image.memory(
        cachedWallpaper!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
      );
    }

    if (pack.id == 'dots') {
      return CustomPaint(
        painter: _DotsPatternPainter(dotColor: pack.accentColor),
        child: const ColoredBox(color: Color(0xFFF8FAFC)),
      );
    }

    if (pack.isClassic) {
      return const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFEFF6FF), Color(0xFFF8FAFC), Color(0xFFF1F5F9)],
          ),
        ),
      );
    }

    final remoteUrl = pack.resolvedWallpaperUrl;
    if (remoteUrl != null && remoteUrl.isNotEmpty) {
      return Image.network(
        remoteUrl,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded) return child;
          return AnimatedOpacity(
            opacity: frame == null ? 0.0 : 1.0,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            child: child,
          );
        },
        errorBuilder: (_, _, _) => _FallbackGradientBackdrop(pack: pack),
      );
    }

    return _FallbackGradientBackdrop(pack: pack);
  }
}

class _FallbackGradientBackdrop extends StatelessWidget {
  final AppThemePack pack;

  const _FallbackGradientBackdrop({required this.pack});

  @override
  Widget build(BuildContext context) {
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
}

class _MiniHomeUiOverlay extends StatelessWidget {
  final AppThemePack pack;

  const _MiniHomeUiOverlay({required this.pack});

  @override
  Widget build(BuildContext context) {
    final isDarkCard = pack.isDarkTheme;
    final cardSurface = isDarkCard
        ? const Color(0xFF1E1914).withValues(alpha: 0.90)
        : Colors.white.withValues(alpha: 0.92);
    final heroCardBg = (pack.id == 'dots' || pack.isClassic)
        ? pack.accentColor
        : cardSurface;
    final heroBarColor = (pack.id == 'dots' || pack.isClassic)
        ? Colors.white.withValues(alpha: 0.85)
        : (isDarkCard
              ? const Color(0xFFFDE68A)
              : pack.accentDeepColor.withValues(alpha: 0.85));
    final tileBorder = isDarkCard
        ? pack.accentLightColor.withValues(alpha: 0.35)
        : Colors.black.withValues(alpha: 0.06);
    final iconColor = isDarkCard ? pack.accentLightColor : pack.accentColor;

    return Padding(
      padding: const EdgeInsets.fromLTRB(7, 10, 7, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: pack.accentColor,
                  border: Border.all(color: Colors.white, width: 1.2),
                ),
              ),
              const SizedBox(width: 5),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 28,
                    height: 3.5,
                    decoration: BoxDecoration(
                      color: (pack.isClassic || pack.id == 'dots')
                          ? const Color(0xFF334155)
                          : Colors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 2.5),
                  Container(
                    width: 18,
                    height: 2.5,
                    decoration: BoxDecoration(
                      color: (pack.isClassic || pack.id == 'dots')
                          ? const Color(0xFF94A3B8)
                          : Colors.white.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            height: 32,
            width: double.infinity,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: heroCardBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tileBorder, width: 0.8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.10),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 34,
                  height: 4,
                  decoration: BoxDecoration(
                    color: heroBarColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: 50,
                  height: 3,
                  decoration: BoxDecoration(
                    color: heroBarColor.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(
                child: _MiniTile(
                  icon: Icons.work_outline_rounded,
                  surface: cardSurface,
                  border: tileBorder,
                  iconColor: iconColor,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: _MiniTile(
                  icon: Icons.auto_awesome_rounded,
                  surface: cardSurface,
                  border: tileBorder,
                  iconColor: iconColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: _MiniTile(
                  icon: Icons.bookmark_outline_rounded,
                  surface: cardSurface,
                  border: tileBorder,
                  iconColor: iconColor,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: _MiniTile(
                  icon: Icons.person_outline_rounded,
                  surface: cardSurface,
                  border: tileBorder,
                  iconColor: iconColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniTile extends StatelessWidget {
  final IconData icon;
  final Color surface;
  final Color border;
  final Color iconColor;

  const _MiniTile({
    required this.icon,
    required this.surface,
    required this.border,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 30,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: border, width: 0.7),
      ),
      child: Center(child: Icon(icon, size: 13, color: iconColor)),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final AppThemePack pack;
  final bool isSelected;
  final bool isDownloaded;
  final bool isDownloading;
  final double? progress;

  const _StatusBadge({
    required this.pack,
    required this.isSelected,
    required this.isDownloaded,
    required this.isDownloading,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final Widget badge;
    if (isDownloading) {
      badge = Container(
        key: const ValueKey('downloading'),
        width: 28,
        height: 28,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A).withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(9),
        ),
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: (progress ?? 0.08).clamp(0.05, 1.0)),
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          builder: (_, val, _) => CircularProgressIndicator(
            value: val > 0.08 ? val : null,
            strokeWidth: 2.2,
            color: Colors.white,
            backgroundColor: Colors.white.withValues(alpha: 0.25),
          ),
        ),
      );
    } else if (!isDownloaded) {
      badge = Container(
        key: const ValueKey('cloud'),
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B).withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.16),
            width: 0.8,
          ),
        ),
        child: const Icon(
          Icons.cloud_download_outlined,
          size: 16,
          color: Colors.white,
        ),
      );
    } else if (isSelected) {
      badge = Container(
        key: const ValueKey('selected'),
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: pack.accentColor,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 1.6),
          boxShadow: [
            BoxShadow(
              color: pack.accentColor.withValues(alpha: 0.45),
              blurRadius: 8,
            ),
          ],
        ),
        child: const Icon(Icons.check_rounded, size: 14, color: Colors.white),
      );
    } else {
      badge = const SizedBox.shrink(key: ValueKey('idle'));
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(scale: animation, child: child),
      ),
      child: badge,
    );
  }
}

class _DotsPatternPainter extends CustomPainter {
  final Color dotColor;

  const _DotsPatternPainter({required this.dotColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = dotColor.withValues(alpha: 0.12);
    const step = 12.0;
    for (double y = 6; y < size.height; y += step) {
      for (double x = 6; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.3, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotsPatternPainter oldDelegate) =>
      oldDelegate.dotColor != dotColor;
}
