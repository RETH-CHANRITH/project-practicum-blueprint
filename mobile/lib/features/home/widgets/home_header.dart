import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import 'greeting_avatar_orb.dart';
import 'live_location_pill.dart';

/// Top row of Home: expressive orb + greeting on the left and the
/// preferred-location pill (tap to change) on the right.
class HomeHeader extends StatefulWidget {
  final String name;
  final String location;
  final bool isLiveLocation;
  final VoidCallback onLocationTap;

  const HomeHeader({
    super.key,
    required this.name,
    required this.location,
    required this.onLocationTap,
    this.isLiveLocation = false,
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
    final firstName = widget.name.trim().split(' ').first;

    return Row(
      children: [
        GreetingAvatarOrb(period: _period),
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
                  _greeting,
                  key: ValueKey(_greeting),
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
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
      ],
    );
  }
}
