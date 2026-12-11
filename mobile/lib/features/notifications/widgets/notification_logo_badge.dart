import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/app_notification.dart';

/// Official JobMatch app logo (or company logo when available) paired with
/// a crisp bottom-right status badge — matching native iOS/fintech push alerts.
class NotificationLogoBadge extends StatelessWidget {
  final AppNotification notification;
  final double size;

  const NotificationLogoBadge({
    super.key,
    required this.notification,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final logoUrl = notification.job?.companyLogoUrl?.trim();
    final hasCompanyLogo = logoUrl != null && logoUrl.isNotEmpty;

    final Color statusColor;
    final IconData statusIcon;
    switch (notification.type) {
      case AppNotificationType.applicationSubmitted:
        statusColor = AppColors.success;
        statusIcon = Icons.check_rounded;
      case AppNotificationType.highMatchJob:
        statusColor = p.accent;
        statusIcon = Icons.auto_awesome_rounded;
      case AppNotificationType.system:
        statusColor = p.accent;
        statusIcon = Icons.notifications_active_rounded;
    }

    Widget appLogoFallback() => Image.asset(
          'assets/images/app_logo.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
        );

    return SizedBox(
      width: size + 4,
      height: size + 4,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(size * 0.28),
              border: Border.all(
                color: p.isDark
                    ? Colors.white.withValues(alpha: 0.14)
                    : const Color(0xFFE2E8F0),
                width: 0.9,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: p.isDark ? 0.28 : 0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(size * 0.26),
              child: hasCompanyLogo
                  ? Padding(
                      padding: const EdgeInsets.all(4),
                      child: Image.network(
                        logoUrl,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => appLogoFallback(),
                      ),
                    )
                  : appLogoFallback(),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 19,
              height: 19,
              decoration: BoxDecoration(
                color: statusColor,
                shape: BoxShape.circle,
                border: Border.all(color: p.surface, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: statusColor.withValues(alpha: 0.35),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Icon(statusIcon, size: 11, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
