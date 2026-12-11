import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/app_notification.dart';
import '../providers/notifications_provider.dart';
import 'notification_logo_badge.dart';

/// Floating real-time notification banner rendered at the top of the app
/// whenever an application is submitted or a new high-match job arrives.
/// Displays the official JobMatch / company logo with frosted-glass depth,
/// swipe-up dismissal, and tap-to-open JobDetailScreen.
class RealtimeNotificationBanner extends StatelessWidget {
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;

  const RealtimeNotificationBanner({
    super.key,
    required this.child,
    required this.navigatorKey,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<NotificationsProvider>();
    final banner = provider.activeBanner;

    return Stack(
      children: [
        child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (widget, anim) {
                  return SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, -1.15),
                      end: Offset.zero,
                    ).animate(anim),
                    child: FadeTransition(
                      opacity: anim,
                      child: widget,
                    ),
                  );
                },
                child: banner == null
                    ? const SizedBox.shrink(key: ValueKey('empty_banner'))
                    : _BannerCard(
                        key: ValueKey(banner.id),
                        notification: banner,
                        onDismiss: () => provider.dismissBanner(),
                        onTap: () {
                          HapticFeedback.lightImpact();
                          provider.markAsRead(banner.id);
                          provider.dismissBanner();
                          final job = banner.job;
                          if (job != null) {
                            navigatorKey.currentState?.pushNamed(
                              AppRouter.jobDetail,
                              arguments: job,
                            );
                          }
                        },
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BannerCard extends StatelessWidget {
  final AppNotification notification;
  final VoidCallback onDismiss;
  final VoidCallback onTap;

  const _BannerCard({
    super.key,
    required this.notification,
    required this.onDismiss,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.9,
      maxScaleFactor: 1.1,
      child: Dismissible(
        key: ValueKey('dismiss_${notification.id}'),
        direction: DismissDirection.up,
        onDismissed: (_) => onDismiss(),
        child: Material(
          color: Colors.transparent,
          child: GestureDetector(
            onTap: onTap,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 13),
                  decoration: BoxDecoration(
                    color: p.surface.withValues(alpha: p.isDark ? 0.92 : 0.95),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: p.isDark
                          ? Colors.white.withValues(alpha: 0.10)
                          : const Color(0xFFE2E8F0),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: p.isDark ? 0.45 : 0.14,
                        ),
                        blurRadius: 28,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      NotificationLogoBadge(
                        notification: notification,
                        size: 44,
                      ),
                      const SizedBox(width: 12),

                      // Notification body
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // App brand header + timestamp (native iOS/Android style)
                            Row(
                              children: [
                                Text(
                                  'JOBMATCH',
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.7,
                                    color: p.accent,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '•  ${l10n.t('now', 'ឥឡូវ')}',
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: p.textMuted,
                                  ),
                                ),
                                const Spacer(),
                                if (notification.matchPercent != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.accentSoft,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${notification.matchPercent}% ${l10n.t('Fit', 'សមស្រប')}',
                                      style: AppTextStyles.caption.copyWith(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: p.accent,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 3),

                            // Title
                            Text(
                              notification.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.bodyMedium.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: p.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),

                            // Message
                            Text(
                              notification.message,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption.copyWith(
                                fontSize: 12.5,
                                height: 1.36,
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),

                      // Subtle dismiss icon
                      GestureDetector(
                        onTap: onDismiss,
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: p.textMuted,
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
    );
  }
}
