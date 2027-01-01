import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/season_atmosphere_overlay.dart';
import '../../notifications/widgets/notification_bell_button.dart';
import 'greeting_avatar_orb.dart';
import 'live_location_pill.dart';

/// Top row of Home: expressive orb + greeting on the left and the
/// preferred-location pill + real-time notification bell on the right.
class HomeHeader extends StatefulWidget {
  final String name;
  final String location;
  final bool isLiveLocation;
  final bool isTrackingSearch;
  final double searchTrackProgress;
  final VoidCallback onLocationTap;
  final VoidCallback? onNotificationsTap;

  const HomeHeader({
    super.key,
    required this.name,
    required this.location,
    required this.onLocationTap,
    this.onNotificationsTap,
    this.isLiveLocation = false,
    this.isTrackingSearch = false,
    this.searchTrackProgress = 0.0,
  });

  /// Returns the Cambodia (ICT, UTC+7) day period for [utcNow].
  static CambodiaDayPeriod periodForUtc(DateTime utcNow) {
    final cambodiaTime = utcNow.toUtc().add(const Duration(hours: 7));
    final h = cambodiaTime.hour;
    if (h >= 5 && h < 12) return CambodiaDayPeriod.morning;
    if (h >= 12 && h < 17) return CambodiaDayPeriod.afternoon;
    if (h >= 17 && h < 21) return CambodiaDayPeriod.evening;
    return CambodiaDayPeriod.night;
  }

  /// Returns the greeting for [utcNow] converted to Cambodia time (ICT, UTC+7).
  static String greetingForUtc(DateTime utcNow) {
    return switch (periodForUtc(utcNow)) {
      CambodiaDayPeriod.morning => 'Good morning',
      CambodiaDayPeriod.afternoon => 'Good afternoon',
      CambodiaDayPeriod.evening => 'Good evening',
      CambodiaDayPeriod.night => 'Good night',
    };
  }

  @override
  State<HomeHeader> createState() => _HomeHeaderState();
}

class _HomeHeaderState extends State<HomeHeader> {
  late CambodiaDayPeriod _period;
  late String _greeting;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final nowUtc = DateTime.now().toUtc();
    _period = HomeHeader.periodForUtc(nowUtc);
    _greeting = HomeHeader.greetingForUtc(nowUtc);
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      final now = DateTime.now().toUtc();
      final nextPeriod = HomeHeader.periodForUtc(now);
      final nextGreeting = HomeHeader.greetingForUtc(now);
      if (nextPeriod != _period || nextGreeting != _greeting) {
        setState(() {
          _period = nextPeriod;
          _greeting = nextGreeting;
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final hasTheme = SeasonAtmosphereOverlay.hasCulturalTheme(context);
    final textShadow = hasTheme
        ? [
            Shadow(
              color: p.isDark
                  ? Colors.black.withValues(alpha: 0.65)
                  : Colors.white.withValues(alpha: 0.85),
              blurRadius: 8,
            ),
          ]
        : null;
    final firstName = widget.name.trim().split(' ').first;
    final localizedGreeting = switch (_period) {
      CambodiaDayPeriod.morning => l10n.greetingMorning,
      CambodiaDayPeriod.afternoon => l10n.greetingAfternoon,
      CambodiaDayPeriod.evening => l10n.greetingEvening,
      CambodiaDayPeriod.night => l10n.t('Good night', 'រាត្រីសួស្តី'),
    };

    return Row(
      children: [
        GreetingAvatarOrb(
          period: _period,
          isTrackingSearch: widget.isTrackingSearch,
          searchTrackProgress: widget.searchTrackProgress,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                layoutBuilder: (currentChild, previousChildren) {
                  return Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      ...previousChildren,
                      ?currentChild,
                    ],
                  );
                },
                child: Text(
                  localizedGreeting,
                  key: ValueKey(localizedGreeting),
                  style: AppTextStyles.caption.copyWith(
                    color: hasTheme
                        ? (p.isDark
                            ? Colors.white.withValues(alpha: 0.84)
                            : const Color(0xFF334155))
                        : p.textSecondary,
                    fontSize: 12.5,
                    fontWeight: hasTheme ? FontWeight.w600 : FontWeight.w500,
                    shadows: textShadow,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                firstName.isEmpty ? 'Job Seeker' : firstName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.h3.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: p.textPrimary,
                  shadows: textShadow,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        LiveLocationPill(
          location: widget.location,
          isLiveGps: widget.isLiveLocation,
          onTap: widget.onLocationTap,
        ),
        if (widget.onNotificationsTap != null) ...[
          const SizedBox(width: 8),
          NotificationBellButton(onTap: widget.onNotificationsTap!),
        ],
      ],
    );
  }
}
