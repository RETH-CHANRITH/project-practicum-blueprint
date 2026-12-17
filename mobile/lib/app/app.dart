import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/config/app_config.dart';
import '../core/theme/app_theme.dart';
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
        ChangeNotifierProvider(create: (_) => ApplyHistoryProvider()),
        ChangeNotifierProvider(
          create: (_) {
            final provider = NotificationsProvider();
            provider.initNativeNotifications(
              onTapPayload: (payload) {
                final match = provider.findByPayload(payload);
                if (match != null) {
                  provider.markAsRead(match.id);
                  if (match.job != null) {
                    navigatorKey.currentState?.pushNamed(
                      AppRouter.jobDetail,
                      arguments: match.job,
                    );
                    return;
                  }
                }
                navigatorKey.currentState?.pushNamed(AppRouter.notifications);
              },
            );
            return provider;
          },
        ),
        ChangeNotifierProvider(create: (_) => PreferencesProvider()..load()),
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
            return TweenAnimationBuilder<double>(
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
            );
          },
          initialRoute: AppRouter.splash,
          onGenerateRoute: AppRouter.generateRoute,
        ),
      ),
    );
  }
}
