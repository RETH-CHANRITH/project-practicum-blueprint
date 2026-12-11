import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/press_scale.dart';

/// Clean, professional Log Out confirmation modal with blurred backdrop,
/// concentric destructive icon badge, signed-in account summary card, and
/// balanced Cancel / Log Out action buttons.
class LogoutConfirmDialog extends StatelessWidget {
  final String displayName;
  final String accountSubtitle;

  const LogoutConfirmDialog({
    super.key,
    required this.displayName,
    required this.accountSubtitle,
  });

  /// Shows the confirmation dialog and returns `true` when the user confirms.
  static Future<bool> show(
    BuildContext context, {
    required String displayName,
    required String accountSubtitle,
  }) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Log Out',
      barrierColor: Colors.black.withValues(alpha: isDark ? 0.62 : 0.42),
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (ctx, _, _) => LogoutConfirmDialog(
        displayName: displayName,
        accountSubtitle: accountSubtitle,
      ),
      transitionBuilder: (ctx, anim, _, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 5 * anim.value,
            sigmaY: 5 * anim.value,
          ),
          child: FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.93, end: 1.0).animate(curved),
              child: child,
            ),
          ),
        );
      },
    );
    return confirmed == true;
  }

  String _initials(String name, String fallback) {
    final source = name.trim().isNotEmpty ? name.trim() : fallback.trim();
    if (source.isEmpty) return 'J';
    final parts = source.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
    }
    return source[0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final hasAccountInfo =
        displayName.trim().isNotEmpty || accountSubtitle.trim().isNotEmpty;
    final cleanName = displayName.trim().isNotEmpty
        ? displayName.trim()
        : accountSubtitle.trim();
    final showSubtitle =
        accountSubtitle.trim().isNotEmpty && accountSubtitle.trim() != cleanName;

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.9,
      maxScaleFactor: 1.15,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Material(
              color: Colors.transparent,
              child: Container(
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: p.isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : p.border,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: p.isDark ? 0.45 : 0.14,
                      ),
                      blurRadius: 32,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Concentric red logout badge
                      Container(
                        width: 74,
                        height: 74,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.error.withValues(
                            alpha: p.isDark ? 0.16 : 0.10,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color(0xFFEF4444),
                                Color(0xFFDC2626),
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.error.withValues(alpha: 0.32),
                                blurRadius: 14,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.logout_rounded,
                            color: Colors.white,
                            size: 25,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Title
                      Text(
                        l10n.logOut,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.h3.copyWith(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.35,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Confirmation message
                      Text(
                        l10n.logOutConfirm,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.body.copyWith(
                          fontSize: 14,
                          height: 1.48,
                          color: p.textSecondary,
                        ),
                      ),

                      // Signed-in account summary card
                      if (hasAccountInfo) ...[
                        const SizedBox(height: 18),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: p.surfaceSubtle,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: p.border),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: p.accentSoft,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  _initials(displayName, accountSubtitle),
                                  style: AppTextStyles.bodyMedium.copyWith(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: p.accent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      cleanName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyles.bodyMedium.copyWith(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                    if (showSubtitle) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        accountSubtitle.trim(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTextStyles.caption.copyWith(
                                          fontSize: 12,
                                          color: p.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.cloud_done_outlined,
                                size: 18,
                                color: AppColors.success,
                              ),
                            ],
                          ),
                        ),
                      ],

                      // Cloud reassurance note
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            size: 14,
                            color: p.textMuted,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              l10n.logOutSyncedHint,
                              textAlign: TextAlign.center,
                              style: AppTextStyles.caption.copyWith(
                                fontSize: 12,
                                color: p.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),

                      // Balanced Cancel & Log Out buttons
                      Row(
                        children: [
                          Expanded(
                            child: PressScale(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                Navigator.pop(context, false);
                              },
                              child: Container(
                                height: 48,
                                decoration: BoxDecoration(
                                  color: p.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: p.border),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  l10n.cancel,
                                  style: AppTextStyles.bodyMedium.copyWith(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: p.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: PressScale(
                              onTap: () {
                                HapticFeedback.mediumImpact();
                                Navigator.pop(context, true);
                              },
                              child: Container(
                                height: 48,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFFEF4444),
                                      Color(0xFFDC2626),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.error.withValues(
                                        alpha: p.isDark ? 0.35 : 0.28,
                                      ),
                                      blurRadius: 12,
                                      offset: const Offset(0, 5),
                                    ),
                                  ],
                                ),
                                alignment: Alignment.center,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.logout_rounded,
                                      color: Colors.white,
                                      size: 17,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      l10n.logOut,
                                      style: AppTextStyles.bodyMedium.copyWith(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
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
