import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/models/season_atmosphere_mode.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/season_atmosphere_painter.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';
import '../../../shared/widgets/theme_reveal_overlay.dart';
import '../providers/preferences_provider.dart';
import 'profile_floating_card.dart';

/// Left-to-Right floating card picker for Cambodia Seasonal Live Wallpaper
/// with real-time live preview before tapping Apply:
///   - Auto (Cambodia Season: May–Oct Rainy, Nov–Apr Dry)
///   - Rainy Season (realistic rain + water droplets + visual lightning peak)
///   - Dry Season (hot Cambodia sun, lens flare, sunbeams, golden rim & shimmer)
///   - Snow (realistic 6-point snowflakes + powdery snow resting on UI surfaces)
///   - Off (clean background)
class ProfileSeasonSheet extends StatefulWidget {
  const ProfileSeasonSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showProfileFloatingCard<void>(
      context: context,
      barrierLabel: 'Season & Weather',
      builder: (_) => const ProfileSeasonSheet(),
    );
  }

  @override
  State<ProfileSeasonSheet> createState() => _ProfileSeasonSheetState();
}

class _ProfileSeasonSheetState extends State<ProfileSeasonSheet> {
  late SeasonAtmosphereMode _draftMode;

  @override
  void initState() {
    super.initState();
    _draftMode = context.read<PreferencesProvider>().seasonMode;
  }

  void _select(SeasonAtmosphereMode mode) {
    HapticFeedback.selectionClick();
    setState(() => _draftMode = mode);
  }

  Future<void> _applySelection() async {
    final prefs = context.read<PreferencesProvider>();
    final reveal = ThemeRevealOverlay.of(context);
    final target = _draftMode;
    final changed = prefs.seasonMode != target;
    HapticFeedback.lightImpact();
    Navigator.pop(context);
    if (!changed) return;
    if (reveal != null) {
      reveal.animateAfterModalDismiss(() => prefs.setSeasonMode(target));
    } else {
      await prefs.setSeasonMode(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PreferencesProvider>();
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF0E1626) : const Color(0xFFF3F5F9);
    final cardBg = isDark ? const Color(0xFF172236) : Colors.white;
    final primaryText = isDark
        ? const Color(0xFFF1F5F9)
        : const Color(0xFF0F172A);
    final secondaryText = isDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);
    final accent = prefs.accentColor;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    final effectivePreview = _draftMode.resolveEffective();
    final cambodiaNow = SeasonAtmosphereMode.cambodiaCurrentSeason();
    final cambodiaNowLabel = cambodiaNow == SeasonAtmosphereMode.rainy
        ? l10n.t('Rainy Season', 'រដូវវស្សា')
        : l10n.t('Dry Season', 'រដូវប្រាំង');

    final helperText = switch (_draftMode) {
      SeasonAtmosphereMode.auto => l10n.t(
        'Follows Cambodia season (Rainy May–Oct, Dry Nov–Apr) • Now: $cambodiaNowLabel',
        'ប្តូរតាមរដូវកម្ពុជា (វស្សា ឧសភា–តុលា, ប្រាំង វិច្ឆិកា–មេសា) • ឥឡូវ៖ $cambodiaNowLabel',
      ),
      SeasonAtmosphereMode.rainy => l10n.t(
        'Realistic rain with water beads on cards & occasional lightning flash (no sound)',
        'ភ្លៀងធ្លាក់ដូចពិត តំណក់ទឹកលើកាត និងពន្លឺផ្លេកបន្ទោរ (គ្មានសំឡេង)',
      ),
      SeasonAtmosphereMode.dry => l10n.t(
        'Hot Cambodia dry-season sunbeams, golden shimmer & warm sunlit rim',
        'ពន្លឺថ្ងៃក្តៅបែបរដូវប្រាំងកម្ពុជា កាំរស្មីមាស និងគែមពន្លឺថ្ងៃ',
      ),
      SeasonAtmosphereMode.snow => l10n.t(
        'Minimalist drifting snow specks & crisp white snow caps resting cleanly on every card',
        'គ្រាប់ព្រិលតូចៗរសាត់យឺតៗ និងព្រិលសស្អាតលើគែមខាងលើគ្រប់កាតទាំងអស់',
      ),
      SeasonAtmosphereMode.off => l10n.t(
        'Clean app background with no live weather atmosphere',
        'ផ្ទៃខាងក្រោយស្អាត ដោយគ្មានបែបផែនអាកាសធាតុ',
      ),
    };

    final applyLabel = switch (_draftMode) {
      SeasonAtmosphereMode.auto => l10n.t(
        'Use Auto (Cambodia Season)',
        'ប្រើស្វ័យប្រវត្តិ (រដូវកម្ពុជា)',
      ),
      SeasonAtmosphereMode.rainy => l10n.t(
        'Apply Rainy Season',
        'អនុវត្តរដូវវស្សា',
      ),
      SeasonAtmosphereMode.dry => l10n.t(
        'Apply Dry Season',
        'អនុវត្តរដូវប្រាំង',
      ),
      SeasonAtmosphereMode.snow => l10n.t('Apply Snow', 'អនុវត្តព្រិល'),
      SeasonAtmosphereMode.off => l10n.t(
        'Turn Off Weather Effect',
        'បិទបែបផែនអាកាសធាតុ',
      ),
    };

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(18, 10, 18, bottomInset + 18),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4.5,
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.20)
                    : Colors.black.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(height: 10),

            // Full-width header (Cancel | Season & Weather)
            SizedBox(
              width: double.infinity,
              height: 34,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: 0,
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 5,
                        ),
                        child: Text(
                          l10n.cancel,
                          style: AppTextStyles.bodyMedium.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: secondaryText,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    l10n.t('Season & Weather', 'រដូវកាល និងអាកាសធាតុ'),
                    style: AppTextStyles.bodyMedium.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: primaryText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Live Animated Preview Window before Apply
            _LiveSeasonPreviewBanner(
              mode: effectivePreview,
              isAuto: _draftMode == SeasonAtmosphereMode.auto,
              isDark: isDark,
              accent: accent,
            ),
            const SizedBox(height: 12),

            // Top row: Snow | Rainy | Dry
            Row(
              children: [
                Expanded(
                  child: _SeasonOptionCard(
                    label: l10n.t('Snow', 'ព្រិល'),
                    subLabel: l10n.t('Soft Snow', 'ព្រិលធ្លាក់'),
                    icon: Icons.ac_unit_rounded,
                    gradient: const [Color(0xFF0284C7), Color(0xFFBAE6FD)],
                    selected: _draftMode == SeasonAtmosphereMode.snow,
                    accent: accent,
                    cardBg: cardBg,
                    primaryText: primaryText,
                    secondaryText: secondaryText,
                    isDark: isDark,
                    onTap: () => _select(SeasonAtmosphereMode.snow),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SeasonOptionCard(
                    label: l10n.t('Rainy', 'រដូវវស្សា'),
                    subLabel: l10n.t('May–Oct', 'ឧសភា–តុលា'),
                    icon: Icons.thunderstorm_rounded,
                    gradient: const [Color(0xFF1E3A8A), Color(0xFF38BDF8)],
                    selected: _draftMode == SeasonAtmosphereMode.rainy,
                    accent: accent,
                    cardBg: cardBg,
                    primaryText: primaryText,
                    secondaryText: secondaryText,
                    isDark: isDark,
                    onTap: () => _select(SeasonAtmosphereMode.rainy),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SeasonOptionCard(
                    label: l10n.t('Dry', 'រដូវប្រាំង'),
                    subLabel: l10n.t('Nov–Apr', 'វិច្ឆិកា–មេសា'),
                    icon: Icons.wb_sunny_rounded,
                    gradient: const [Color(0xFFEA580C), Color(0xFFFBBF24)],
                    selected: _draftMode == SeasonAtmosphereMode.dry,
                    accent: accent,
                    cardBg: cardBg,
                    primaryText: primaryText,
                    secondaryText: secondaryText,
                    isDark: isDark,
                    onTap: () => _select(SeasonAtmosphereMode.dry),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Bottom row: Auto (Cambodia) | Off
            Row(
              children: [
                Expanded(
                  child: _SeasonOptionCard(
                    label: l10n.t('Auto', 'ស្វ័យប្រវត្តិ'),
                    subLabel: l10n.t('Cambodia', 'កម្ពុជា'),
                    icon: Icons.public_rounded,
                    gradient: const [Color(0xFF0EA5E9), Color(0xFFF59E0B)],
                    selected: _draftMode == SeasonAtmosphereMode.auto,
                    accent: accent,
                    cardBg: cardBg,
                    primaryText: primaryText,
                    secondaryText: secondaryText,
                    isDark: isDark,
                    onTap: () => _select(SeasonAtmosphereMode.auto),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SeasonOptionCard(
                    label: l10n.t('Off', 'បិទ'),
                    subLabel: l10n.t('Clean UI', 'ធម្មតា'),
                    icon: Icons.block_rounded,
                    gradient: isDark
                        ? const [Color(0xFF334155), Color(0xFF1E293B)]
                        : const [Color(0xFF94A3B8), Color(0xFFCBD5E1)],
                    selected: _draftMode == SeasonAtmosphereMode.off,
                    accent: accent,
                    cardBg: cardBg,
                    primaryText: primaryText,
                    secondaryText: secondaryText,
                    isDark: isDark,
                    onTap: () => _select(SeasonAtmosphereMode.off),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Dynamic helper caption explaining the chosen atmosphere
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Text(
                helperText,
                key: ValueKey(_draftMode),
                textAlign: TextAlign.center,
                style: AppTextStyles.caption.copyWith(
                  fontSize: 12,
                  height: 1.38,
                  color: secondaryText,
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Apply CTA — closes card & sweeps new season smoothly like Accent Color
            PressScale(
              onTap: _applySelection,
              pressedScale: 0.98,
              child: Container(
                width: double.infinity,
                height: 50,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.28),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    applyLabel,
                    key: ValueKey(applyLabel),
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Live animated preview banner inside [ProfileSeasonSheet] showing the real
/// falling weather + surface edge (snow / water beads / sunlit rim) before Apply.
class _LiveSeasonPreviewBanner extends StatefulWidget {
  final SeasonAtmosphereMode mode;
  final bool isAuto;
  final bool isDark;
  final Color accent;

  const _LiveSeasonPreviewBanner({
    required this.mode,
    required this.isAuto,
    required this.isDark,
    required this.accent,
  });

  @override
  State<_LiveSeasonPreviewBanner> createState() =>
      _LiveSeasonPreviewBannerState();
}

class _LiveSeasonPreviewBannerState extends State<_LiveSeasonPreviewBanner>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _previewElapsed = ValueNotifier<double>(0.0);
  double _elapsed = 0.0;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final dt = _last == Duration.zero
          ? 0.016
          : (elapsed - _last).inMicroseconds / 1000000.0;
      _last = elapsed;
      if (!mounted) return;
      _elapsed += dt.clamp(0.001, 0.05);
      _previewElapsed.value = _elapsed;
      setState(() {});
    });
    if (widget.mode != SeasonAtmosphereMode.off) {
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(covariant _LiveSeasonPreviewBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mode == SeasonAtmosphereMode.off) {
      if (_ticker.isActive) _ticker.stop();
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _previewElapsed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bgColors = switch (widget.mode) {
      SeasonAtmosphereMode.rainy => const [
        Color(0xFF0A1426),
        Color(0xFF162844),
      ],
      SeasonAtmosphereMode.dry =>
        widget.isDark
            ? const [Color(0xFF1F160E), Color(0xFF3A2312)]
            : const [Color(0xFFFEF3C7), Color(0xFFFDE68A)],
      SeasonAtmosphereMode.snow => const [Color(0xFF0A192F), Color(0xFF142C4A)],
      SeasonAtmosphereMode.auto || SeasonAtmosphereMode.off =>
        widget.isDark
            ? const [Color(0xFF111C2F), Color(0xFF18263E)]
            : const [Color(0xFFEFF4FB), Color(0xFFE2ECF8)],
    };

    final previewIsDark = widget.mode == SeasonAtmosphereMode.dry
        ? widget.isDark
        : true;
    final modeTitle = switch (widget.mode) {
      SeasonAtmosphereMode.rainy => l10n.t(
        'Rainy Preview',
        'មើលជាមុន • រដូវវស្សា',
      ),
      SeasonAtmosphereMode.dry => l10n.t(
        'Dry Preview',
        'មើលជាមុន • រដូវប្រាំង',
      ),
      SeasonAtmosphereMode.snow => l10n.t('Snow Preview', 'មើលជាមុន • ព្រិល'),
      SeasonAtmosphereMode.auto || SeasonAtmosphereMode.off => l10n.t(
        'Clean Background',
        'ផ្ទៃខាងក្រោយធម្មតា',
      ),
    };

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
        height: 108,
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: bgColors,
          ),
          border: Border.all(
            color: widget.isDark
                ? Colors.white.withValues(alpha: 0.10)
                : Colors.black.withValues(alpha: 0.08),
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Live miniature weather atmosphere
            if (widget.mode != SeasonAtmosphereMode.off)
              RepaintBoundary(
                child: CustomPaint(
                  painter: SeasonAtmospherePainter(
                    mode: widget.mode,
                    elapsedSeconds: _elapsed,
                    intensity: 1.0,
                    isDark: previewIsDark,
                  ),
                ),
              ),

            // Live badge in top-left
            Positioned(
              top: 10,
              left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.34),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: widget.mode == SeasonAtmosphereMode.off
                            ? Colors.white54
                            : widget.accent,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      modeTitle,
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Miniature Search bar pill showing live Snow / Raindrops / Sunlit rim
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: SnowCapOverlay(
                borderRadius: 14,
                thickness: 5.0,
                horizontalInset: 10,
                seed: 77,
                overrideMode: widget.mode,
                elapsedOverride: _previewElapsed,
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: previewIsDark
                        ? const Color(0xFF172338).withValues(alpha: 0.90)
                        : Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: previewIsDark
                          ? Colors.white.withValues(alpha: 0.10)
                          : Colors.black.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 16,
                        color: previewIsDark ? Colors.white54 : Colors.black45,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        l10n.t(
                          'Search jobs, companies...',
                          'ស្វែងរកការងារ ក្រុមហ៊ុន...',
                        ),
                        style: AppTextStyles.caption.copyWith(
                          fontSize: 12,
                          color: previewIsDark
                              ? Colors.white60
                              : Colors.black45,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeasonOptionCard extends StatelessWidget {
  final String label;
  final String subLabel;
  final IconData icon;
  final List<Color> gradient;
  final bool selected;
  final Color accent;
  final Color cardBg;
  final Color primaryText;
  final Color secondaryText;
  final bool isDark;
  final VoidCallback onTap;

  const _SeasonOptionCard({
    required this.label,
    required this.subLabel,
    required this.icon,
    required this.gradient,
    required this.selected,
    required this.accent,
    required this.cardBg,
    required this.primaryText,
    required this.secondaryText,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: onTap,
      pressedScale: 0.96,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: isDark ? 0.16 : 0.08)
              : cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? accent
                : (isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.07)),
            width: selected ? 2.0 : 1.0,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: gradient,
                ),
                boxShadow: [
                  BoxShadow(
                    color: gradient.first.withValues(alpha: 0.30),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(icon, color: Colors.white, size: 19),
            ),
            const SizedBox(height: 7),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyMedium.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? accent : primaryText,
              ),
            ),
            const SizedBox(height: 1.5),
            Text(
              subLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(
                fontSize: 10,
                color: secondaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
