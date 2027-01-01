import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/press_scale.dart';
import '../providers/preferences_provider.dart';
import 'profile_floating_card.dart';

/// Studio-grade real-time Font Size sheet:
/// Dragging the slider or tapping a preset smoothly scales BOTH the live
/// preview card AND the entire app behind the sheet in real time.
/// Canceling or dismissing reverts cleanly; tapping Apply persists globally.
class ProfileFontSizeSheet extends StatefulWidget {
  const ProfileFontSizeSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showProfileFloatingCard<void>(
      context: context,
      barrierLabel: 'Font Size',
      builder: (_) => const ProfileFontSizeSheet(),
    );
  }

  @override
  State<ProfileFontSizeSheet> createState() => _ProfileFontSizeSheetState();
}

class _ProfileFontSizeSheetState extends State<ProfileFontSizeSheet> {
  late final PreferencesProvider _prefs;
  late final double _initialScale;
  late double _draftScale;
  bool _committed = false;

  @override
  void initState() {
    super.initState();
    _prefs = context.read<PreferencesProvider>();
    _initialScale = _prefs.textScale;
    _draftScale = _initialScale;
  }

  @override
  void dispose() {
    // If user swiped down or tapped outside without tapping Apply, revert cleanly
    if (!_committed && (_prefs.textScale - _initialScale).abs() >= 0.005) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _prefs.previewTextScale(_initialScale);
      });
    }
    super.dispose();
  }

  int _indexForScale(double scale) {
    final opts = PreferencesProvider.fontSizeOptions;
    int best = 1;
    double minDiff = double.infinity;
    for (int i = 0; i < opts.length; i++) {
      final diff = (opts[i].scale - scale).abs();
      if (diff < minDiff) {
        minDiff = diff;
        best = i;
      }
    }
    return best;
  }

  void _selectScale(double scale) {
    if ((_draftScale - scale).abs() < 0.005) return;
    HapticFeedback.selectionClick();
    setState(() => _draftScale = scale);
    // Live real-time update across the entire app
    _prefs.previewTextScale(scale);
  }

  void _cancel() {
    _committed = true;
    _prefs.previewTextScale(_initialScale);
    Navigator.pop(context);
  }

  Future<void> _apply() async {
    _committed = true;
    HapticFeedback.lightImpact();
    await _prefs.setTextScale(_draftScale);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isDark = p.isDark;
    final prefs = context.watch<PreferencesProvider>();
    final accentOpt = prefs.accentOption;
    final accent = accentOpt.color;
    final sheetBg = isDark ? const Color(0xFF0C1322) : const Color(0xFFF4F7FB);
    final stageBg = isDark ? const Color(0xFF131D31) : Colors.white;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    final opts = PreferencesProvider.fontSizeOptions;
    final l10n = context.l10n;
    final currentIndex = _indexForScale(_draftScale);
    final rawLabel = opts[currentIndex].label;
    String localizedOptLabel(String label) => switch (label) {
      'Small' => l10n.small,
      'Large' => l10n.large,
      'XL' => l10n.xl,
      _ => l10n.defaultLabel,
    };
    final currentLabel = localizedOptLabel(rawLabel);
    final pct = (_draftScale * 100).round();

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

          // Full-width navigation header (keep chrome crisp at 1.0x scale)
          MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.0)),
            child: SizedBox(
              width: double.infinity,
              height: 36,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: 0,
                    child: GestureDetector(
                      onTap: _cancel,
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
                    l10n.fontSize,
                    style: AppTextStyles.bodyMedium.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: p.textPrimary,
                    ),
                  ),
                  if ((_draftScale - 1.0).abs() >= 0.01)
                    Positioned(
                      right: 0,
                      child: GestureDetector(
                        onTap: () => _selectScale(1.0),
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
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Live Real-Time Preview Stage
          AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: stageBg,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: accent.withValues(alpha: isDark ? 0.24 : 0.16),
                width: 1.1,
              ),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: isDark ? 0.12 : 0.07),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top studio caption (fixed 1.0x so badge never wraps)
                MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(1.0)),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.6),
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
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: Text(
                            '$currentLabel • $pct%',
                            key: ValueKey(pct),
                            style: TextStyle(
                              color: accent,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Smoothly scaling Job Card sample (uses live app MediaQuery textScaler)
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Senior Flutter Developer',
                        style: AppTextStyles.h3.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: p.textPrimary,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'ABA Bank • Phnom Penh • \$1,800/mo',
                        style: AppTextStyles.caption.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        l10n.t(
                          'Drag the slider below to adjust text readability in real time across Home, Search, Matches, Saved, and Job Details.',
                          'អូសបន្ទាត់ខាងក្រោម ដើម្បីកែសម្រួលទំហំអក្សរភ្លាមៗទូទាំងកម្មវិធី JobMatch ។',
                        ),
                        style: AppTextStyles.bodySmall.copyWith(
                          fontSize: 13,
                          color: p.textSecondary,
                          height: 1.42,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _PreviewTag(label: 'Flutter', accent: accent, p: p),
                          _PreviewTag(label: 'Full-Time', accent: accent, p: p),
                          _PreviewTag(label: '94% Match', accent: accent, p: p),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Tactile Stepped Slider + Preset Pills Card (fixed 1.0x chrome)
          MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.0)),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                color: stageBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: p.border),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => _selectScale(opts.first.scale),
                        child: Text(
                          'A',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: p.textSecondary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: accent,
                            inactiveTrackColor: isDark
                                ? const Color(0xFF24324D)
                                : const Color(0xFFE2E8F0),
                            thumbColor: Colors.white,
                            overlayColor: accent.withValues(alpha: 0.16),
                            trackHeight: 4.5,
                            activeTickMarkColor: Colors.white.withValues(
                              alpha: 0.75,
                            ),
                            inactiveTickMarkColor: p.textSecondary.withValues(
                              alpha: 0.35,
                            ),
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 11.5,
                              elevation: 3,
                            ),
                          ),
                          child: Slider(
                            value: currentIndex.toDouble(),
                            min: 0,
                            max: (opts.length - 1).toDouble(),
                            divisions: opts.length - 1,
                            onChanged: (val) {
                              final idx = val.round().clamp(0, opts.length - 1);
                              _selectScale(opts[idx].scale);
                            },
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => _selectScale(opts.last.scale),
                        child: Text(
                          'A',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: p.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: List.generate(opts.length, (i) {
                      final active = i == currentIndex;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            left: i == 0 ? 0 : 4,
                            right: i == opts.length - 1 ? 0 : 4,
                          ),
                          child: PressScale(
                            onTap: () => _selectScale(opts[i].scale),
                            pressedScale: 0.94,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOutCubic,
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: active ? p.accentSoft : p.surfaceSubtle,
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: active
                                      ? accent.withValues(alpha: 0.5)
                                      : Colors.transparent,
                                ),
                              ),
                              child: Text(
                                localizedOptLabel(opts[i].label),
                                style: AppTextStyles.caption.copyWith(
                                  fontSize: 11.5,
                                  fontWeight: active
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: active ? accent : p.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Primary Apply CTA (fixed 1.0x button label)
          MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.0)),
            child: PressScale(
              onTap: _apply,
              pressedScale: 0.98,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                width: double.infinity,
                height: 54,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [accentOpt.color, accentOpt.lightColor],
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: isDark ? 0.34 : 0.28),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.text_fields_rounded,
                      color: Colors.white,
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: Text(
                        l10n.isKhmer
                            ? 'អនុវត្តទំហំ $currentLabel ($pct%)'
                            : 'Apply $currentLabel Size ($pct%)',
                        key: ValueKey('${currentLabel}_${l10n.isKhmer}'),
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: Colors.white,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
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
  }
}

class _PreviewTag extends StatelessWidget {
  final String label;
  final Color accent;
  final AppThemePalette p;

  const _PreviewTag({
    required this.label,
    required this.accent,
    required this.p,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: p.accentSoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: AppTextStyles.caption.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: accent,
        ),
      ),
    );
  }
}
