import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/app_theme_pack.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/theme_reveal_overlay.dart';
import '../providers/preferences_provider.dart';
import 'profile_floating_card.dart';
import 'theme_mini_phone_card.dart';

/// Dedicated floating-card Themes picker matching JobMatch's Profile modal
/// design language (`showProfileFloatingCard`, `Cancel | Themes | Reset`,
/// `LIVE PREVIEW` stage, ABA-style Mini-Phone cultural theme cards with on-demand
/// `☁️↓` cloud download, and full-width Apply CTA with 580ms circular reveal).
class ProfileThemesSheet extends StatefulWidget {
  const ProfileThemesSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showProfileFloatingCard<void>(
      context: context,
      barrierLabel: 'Themes',
      maxHeightFactor: 0.88,
      builder: (_) => const ProfileThemesSheet(),
    );
  }

  @override
  State<ProfileThemesSheet> createState() => _ProfileThemesSheetState();
}

class _ProfileThemesSheetState extends State<ProfileThemesSheet> {
  final _carouselController = ScrollController();
  late String _draftPackId;
  bool _isDownloading = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final prefs = context.read<PreferencesProvider>();
    _draftPackId = prefs.activeThemePackId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = context.read<PreferencesProvider>();
      p.fetchThemeCatalog();
      final idx = p.themePacks.indexWhere((t) => t.id == _draftPackId);
      if (idx > 0) _scrollCardIntoView(idx, animate: false);
    });
  }

  @override
  void dispose() {
    _carouselController.dispose();
    super.dispose();
  }

  void _scrollCardIntoView(int index, {bool animate = true}) {
    if (!_carouselController.hasClients) return;
    const itemExtent = 119.0; // 108 card width + 11 separator
    final viewport = _carouselController.position.viewportDimension;
    final target = ((index * itemExtent) - (viewport - 108) / 2 + 14).clamp(
      0.0,
      _carouselController.position.maxScrollExtent,
    );
    if (animate) {
      _carouselController.animateTo(
        target,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    } else {
      _carouselController.jumpTo(target);
    }
  }

  AppThemePack _selectedPack(PreferencesProvider prefs) =>
      AppThemePack.byId(_draftPackId, prefs.themePacks);

  Future<void> _onTapMiniPhone(
    PreferencesProvider prefs,
    AppThemePack pack,
    int index,
  ) async {
    HapticFeedback.selectionClick();
    _scrollCardIntoView(index);
    if (_errorText != null || _draftPackId != pack.id) {
      setState(() {
        _draftPackId = pack.id;
        _errorText = null;
      });
    }
  }

  Future<void> _applySelection(
    PreferencesProvider prefs,
    AppStrings l10n,
  ) async {
    if (_isDownloading) return;
    final pack = _selectedPack(prefs);
    final reveal = ThemeRevealOverlay.of(context);
    HapticFeedback.lightImpact();

    if (!prefs.isThemePackDownloaded(pack.id)) {
      setState(() {
        _isDownloading = true;
        _errorText = null;
      });
      final ok = await prefs.downloadAndApplyThemePack(
        pack,
        applyImmediately: false,
      );
      if (!mounted) return;
      setState(() => _isDownloading = false);
      if (!ok) {
        setState(() {
          _errorText = l10n.t(
            'Could not download "${pack.name}". Check your internet and try again.',
            'មិនអាចទាញយក "${pack.nameKh}" បានទេ។ សូមពិនិត្យអ៊ីនធឺណិត ហើយព្យាយាមម្តងទៀត។',
          );
        });
        return;
      }
    }

    final changed = prefs.activeThemePackId != pack.id;
    Navigator.pop(context);
    if (!changed) return;
    if (reveal != null) {
      reveal.animateAfterModalDismiss(() => prefs.selectThemePack(pack));
    } else {
      prefs.selectThemePack(pack);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PreferencesProvider>();
    final p = context.palette;
    final l10n = context.l10n;
    final isDark = p.isDark;
    final sheetBg = isDark ? const Color(0xFF0C1322) : const Color(0xFFF4F7FB);
    final stageBg = isDark ? const Color(0xFF131D31) : Colors.white;

    final packs = prefs.themePacks;
    final pack = _selectedPack(prefs);
    final accent = pack.accentColor;
    final isDownloaded = prefs.isThemePackDownloaded(pack.id);
    final dlProgress = prefs.themeDownloadProgress(pack.id);
    final cachedBytes = prefs.cachedWallpaperFor(pack.id);
    final bottomInset = MediaQuery.of(context).padding.bottom;

    final statusPillLabel = pack.isClassic
        ? l10n.t('Default', 'លំនាំដើម')
        : l10n.t('Ready', 'រួចរាល់');

    final ctaLabel = _isDownloading
        ? l10n.t('Loading ${pack.name}...', 'កំពុងដំណើរការ ${pack.nameKh}...')
        : (l10n.isKhmer
              ? 'អនុវត្តផ្ទៃ ${pack.nameKh}'
              : 'Apply ${pack.name} Theme');

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        border: Border(
          top: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.04),
          ),
        ),
      ),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, 10, 20, bottomInset + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
            Container(
              width: 38,
              height: 4.5,
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.18)
                    : Colors.black.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(height: 12),

            // Navigation header (Cancel | Themes | Reset)
            SizedBox(
              width: double.infinity,
              height: 36,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: 0,
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context),
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        child: Text(
                          l10n.cancel,
                          style: AppTextStyles.bodyMedium.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: p.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    l10n.t('Themes', 'ផ្ទៃកម្មវិធី'),
                    style: AppTextStyles.bodyMedium.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: p.textPrimary,
                    ),
                  ),
                  Positioned(
                    right: 0,
                    child: IgnorePointer(
                      ignoring: _draftPackId == 'classic',
                      child: AnimatedOpacity(
                        opacity: _draftPackId != 'classic' ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: AnimatedScale(
                          scale: _draftPackId != 'classic' ? 1.0 : 0.85,
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutBack,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              _scrollCardIntoView(0);
                              setState(() {
                                _draftPackId = 'classic';
                                _errorText = null;
                              });
                            },
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 6,
                              ),
                              child: Text(
                                l10n.reset,
                                style: AppTextStyles.bodyMedium.copyWith(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: accent,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // LIVE PREVIEW Stage Card (mirrors Accent Color floating modal)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: stageBg,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: accent.withValues(alpha: isDark ? 0.28 : 0.18),
                  width: 1.1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.65),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        l10n.livePreview,
                        style: AppTextStyles.caption.copyWith(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.9,
                          color: p.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 260),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(
                                alpha: isDark ? 0.18 : 0.10,
                              ),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 200),
                              child: Text(
                                '${pack.localizedName(isKhmer: l10n.isKhmer)} • $statusPillLabel',
                                key: ValueKey('${pack.id}_$statusPillLabel'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 11),
                  _ThemeLiveStageBanner(
                    pack: pack,
                    cachedBytes: cachedBytes,
                    isDarkUi: isDark,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // CAMBODIAN THEMES Card with horizontal ABA-style Mini-Phone Cards
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(0, 14, 0, 14),
              decoration: BoxDecoration(
                color: stageBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: p.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.t('CAMBODIAN THEMES', 'ផ្ទៃវប្បធម៌ខ្មែរ'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                              color: p.textMuted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          l10n.isKhmer
                              ? '${packs.length} ផ្ទៃ'
                              : '${packs.length} themes',
                          style: AppTextStyles.caption.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: p.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 198,
                    child: ListView.separated(
                      controller: _carouselController,
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
                      itemCount: packs.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 11),
                      itemBuilder: (context, index) {
                        final item = packs[index];
                        return ThemeMiniPhoneCard(
                          pack: item,
                          isSelected: _draftPackId == item.id,
                          isDownloaded: prefs.isThemePackDownloaded(item.id),
                          isKhmer: l10n.isKhmer,
                          downloadProgress: prefs.themeDownloadProgress(
                            item.id,
                          ),
                          cachedWallpaper: prefs.cachedWallpaperFor(item.id),
                          onTap: () => _onTapMiniPhone(prefs, item, index),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),

            // Inline error banner if download fails offline
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _errorText != null
                  ? Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _errorText!,
                          style: AppTextStyles.caption.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFFEF4444),
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            const SizedBox(height: 16),

            // Full-width Primary Apply / Download CTA (matching Accent Color CTA)
            PressScale(
              onTap: _isDownloading ? null : () => _applySelection(prefs, l10n),
              pressedScale: 0.98,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                width: double.infinity,
                height: 54,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [pack.accentColor, pack.accentLightColor],
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: pack.accentColor.withValues(
                        alpha: isDark ? 0.36 : 0.28,
                      ),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_isDownloading)
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          value: (dlProgress != null && dlProgress > 0.08)
                              ? dlProgress
                              : null,
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    else
                      Icon(
                        isDownloaded
                            ? Icons.auto_awesome_mosaic_rounded
                            : Icons.cloud_download_outlined,
                        color: Colors.white,
                        size: 19,
                      ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: Text(
                          ctaLabel,
                          key: ValueKey(ctaLabel),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.1,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Live themed Home-card preview banner inside the `LIVE PREVIEW` stage.
class _ThemeLiveStageBanner extends StatelessWidget {
  final AppThemePack pack;
  final Uint8List? cachedBytes;
  final bool isDarkUi;

  const _ThemeLiveStageBanner({
    required this.pack,
    required this.cachedBytes,
    required this.isDarkUi,
  });

  @override
  Widget build(BuildContext context) {
    final cardSurface = isDarkUi
        ? const Color(0xFF121B2D).withValues(alpha: 0.90)
        : Colors.white.withValues(alpha: 0.93);
    final titleColor = isDarkUi ? Colors.white : const Color(0xFF0F172A);
    final subColor = isDarkUi
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);
    final remoteUrl = pack.resolvedWallpaperUrl;

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: 112,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 360),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                final zoom = Tween<double>(begin: 1.04, end: 1.0).animate(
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
                children: [...previousChildren, ?currentChild],
              ),
              child: SizedBox.expand(
                key: ValueKey('${pack.id}_${cachedBytes != null}'),
                child: pack.hasLocalAsset
                    ? Image.asset(
                        pack.assetPath!,
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                        gaplessPlayback: true,
                      )
                    : cachedBytes != null && cachedBytes!.isNotEmpty
                    ? Image.memory(
                        cachedBytes!,
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                        gaplessPlayback: true,
                      )
                    : (remoteUrl != null && remoteUrl.isNotEmpty)
                    ? Image.network(
                        remoteUrl,
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => _GradientFill(pack: pack),
                      )
                    : _GradientFill(pack: pack),
              ),
            ),
            // Crisp readability scrim
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.14),
                    Colors.black.withValues(alpha: 0.36),
                  ],
                ),
              ),
            ),
            // Mini JobMatch Card preview floating over the selected theme wallpaper
            Center(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: cardSurface,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: pack.accentColor.withValues(alpha: 0.28),
                  ),
                ),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: pack.accentColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        Icons.work_rounded,
                        color: pack.accentColor,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Senior Flutter Engineer',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodyMedium.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: titleColor,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'ABA Bank • Phnom Penh',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 11,
                              color: subColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4.5,
                      ),
                      decoration: BoxDecoration(
                        color: pack.accentColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        '94% Fit',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GradientFill extends StatelessWidget {
  final AppThemePack pack;

  const _GradientFill({required this.pack});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: pack.gradientColors,
        ),
      ),
    );
  }
}
