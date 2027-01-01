import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/config/app_config.dart';
import '../core/theme/app_theme.dart';
import '../data/repositories/jobs_repository.dart';
import '../features/auth/providers/auth_provider.dart';
import '../features/bookmarks/providers/bookmarks_provider.dart';
import '../features/home/providers/jobs_provider.dart';
import '../features/home/providers/location_provider.dart';
import '../features/matching/providers/ai_chat_provider.dart';
import '../features/matching/providers/matching_provider.dart';
import '../features/notifications/providers/notifications_provider.dart';
import '../features/notifications/widgets/realtime_notification_banner.dart';
import '../features/profile/providers/apply_history_provider.dart';
import '../features/profile/providers/preferences_provider.dart';
import '../shared/widgets/season_atmosphere_overlay.dart';
import '../shared/widgets/theme_reveal_overlay.dart';
import 'app_router.dart';

/// Root Application Widget configuring global providers and routing.
class JobMatchApp extends StatelessWidget {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  const JobMatchApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => JobsProvider()),
        ChangeNotifierProvider(create: (_) => LocationProvider()),
        ChangeNotifierProvider(create: (_) => MatchingProvider()),
        ChangeNotifierProvider(create: (_) => AiChatProvider()),
        ChangeNotifierProvider(create: (_) => BookmarksProvider()),
        ChangeNotifierProvider(
          create: (_) {
            final jobsRepo = JobsRepository();
            return ApplyHistoryProvider(
              jobResolver: (id) async {
                try {
                  return await jobsRepo.getJobDetail(id);
                } catch (_) {
                  return null;
                }
              },
            );
          },
        ),
        ChangeNotifierProvider(
          create: (_) {
            final provider = NotificationsProvider();
            provider.initNativeNotifications(
              onTapPayload: (payload) {
                final nav = navigatorKey.currentState;
                // If app is still on Splash / hasn't loaded the user's inbox yet,
                // defer tap routing until MainNavigationScreen finishes mounting.
                if (nav == null || !provider.isUserLoaded) {
                  provider.queueTapPayload(payload);
                  return;
                }
                final match = provider.findByPayload(payload);
                if (match != null) {
                  provider.markAsRead(match.id);
                  if (match.job != null) {
                    nav.pushNamed(AppRouter.jobDetail, arguments: match.job);
                    return;
                  }
                }
                nav.pushNamed(AppRouter.notifications);
              },
            );
            return provider;
          },
        ),
        ChangeNotifierProxyProvider<AuthProvider, PreferencesProvider>(
          create: (_) => PreferencesProvider()..load(),
          update: (_, auth, prefs) {
            final p = prefs ?? (PreferencesProvider()..load());
            final uid = auth.isAuthenticated ? auth.currentUser?.id : null;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              p.syncWithUserId(uid);
            });
            return p;
          },
        ),
      ],
      child: Consumer<PreferencesProvider>(
        builder: (context, prefs, _) => MaterialApp(
          navigatorKey: navigatorKey,
          title: AppConfig.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(prefs.accentColor),
          darkTheme: AppTheme.dark(prefs.accentColor),
          themeMode: prefs.effectiveThemeMode,
          themeAnimationDuration: Duration.zero,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final overlayStyle =
                (isDark
                        ? SystemUiOverlayStyle.light
                        : SystemUiOverlayStyle.dark)
                    .copyWith(statusBarColor: Colors.transparent);
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: overlayStyle,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(end: prefs.textScale),
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                builder: (context, animatedScale, innerChild) {
                  return MediaQuery(
                    data: mq.copyWith(
                      textScaler: TextScaler.linear(animatedScale),
                    ),
                    child: innerChild!,
                  );
                },
                child: ThemeRevealOverlay(
                  child: SeasonAtmosphereOverlay(
                    child: RealtimeNotificationBanner(
                      navigatorKey: navigatorKey,
                      child: child ?? const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            );
          },
          initialRoute: AppRouter.splash,
          onGenerateRoute: AppRouter.generateRoute,
        ),
      ),
    );
  }
}
