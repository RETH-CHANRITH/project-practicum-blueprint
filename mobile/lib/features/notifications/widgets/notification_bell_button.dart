import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../providers/notifications_provider.dart';

/// Compact circular bell button with a live unread badge, placed in HomeHeader.
class NotificationBellButton extends StatelessWidget {
  final VoidCallback onTap;

  const NotificationBellButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    int unread = 0;
    try {
      unread = context.watch<NotificationsProvider>().unreadCount;
    } catch (_) {
      unread = 0;
    }

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: p.surface,
              shape: BoxShape.circle,
              border: Border.all(color: p.border),
              boxShadow: [
                BoxShadow(
                  color: p.shadowColor,
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Icon(
              unread > 0
                  ? Icons.notifications_active_outlined
                  : Icons.notifications_none_rounded,
              size: 20,
              color: unread > 0 ? p.accent : p.textPrimary,
            ),
          ),
          Positioned(
            top: -2,
            right: -2,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              switchInCurve: Curves.easeOutBack,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, anim) => ScaleTransition(
                scale: anim,
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: unread > 0
                  ? Container(
                      key: ValueKey('badge_$unread'),
                      constraints:
                          const BoxConstraints(minWidth: 18, minHeight: 18),
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        color: AppColors.error,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: p.background, width: 1.8),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        unread > 9 ? '9+' : '$unread',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          height: 1.0,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(key: ValueKey('badge_empty')),
            ),
          ),
        ],
      ),
    );
  }
}
