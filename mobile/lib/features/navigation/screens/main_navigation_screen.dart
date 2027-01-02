import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../auth/providers/auth_provider.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../../bookmarks/screens/bookmarks_screen.dart';
import '../../home/providers/jobs_provider.dart';
import '../../home/providers/location_provider.dart';
import '../../home/screens/home_screen.dart';
import '../../matching/providers/matching_provider.dart';
import '../../matching/screens/matching_screen.dart';
import '../../notifications/providers/notifications_provider.dart';
import '../../matching/providers/ai_chat_provider.dart';
import '../../profile/providers/apply_history_provider.dart';
import '../../profile/providers/preferences_provider.dart';
import '../../profile/screens/profile_screen.dart';
import '../../search/screens/search_screen.dart';
import '../../../shared/widgets/season_atmosphere_overlay.dart';
import '../widgets/animated_nav_bar_shell.dart';
import '../widgets/keep_alive_tab.dart';
import '../widgets/nav_bar_visibility_scope.dart';

/// Main bottom navigation shell hosting Home, Search, Matches, Saved, and Profile.
class MainNavigationScreen extends StatefulWidget {
  final int initialIndex;

  const MainNavigationScreen({super.key, this.initialIndex = 0});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with WidgetsBindingObserver {
  late int _currentIndex;
  late double _pagePosition;
  late final PageController _pageController;
  late final List<Widget> _screens;
  bool _isNavBarVisible = true;
  double _accumulatedScrollDelta = 0.0;
  MatchingProvider? _matchingProvider;
  NotificationsProvider? _notificationsProvider;
  PreferencesProvider? _preferencesProvider;
  bool? _lastNotifEnabledPref;
  bool? _lastIsKhmerPref;
  final ValueNotifier<int> _profileVisitNotifier = ValueNotifier<int>(0);
  int _lastNotifiedPageIndex = 0;
  SystemUiOverlayStyle? _lastOverlayStyle;

  static const double _toggleThreshold = 14.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentIndex = widget.initialIndex;
    _pagePosition = widget.initialIndex.toDouble();
    _pageController = PageController(initialPage: widget.initialIndex)
      ..addListener(_onPageScroll);
    _screens = [
      KeepAliveTab(child: HomeScreen(onSeeAllMatches: () => _selectTab(2))),
      const KeepAliveTab(child: SearchScreen()),
      const KeepAliveTab(child: MatchingScreen()),
      KeepAliveTab(child: BookmarksScreen(onBrowseJobs: () => _selectTab(0))),
      KeepAliveTab(
        child: ProfileScreen(
          onOpenMatches: () => _selectTab(2),
          onOpenSaved: () => _selectTab(3),
          visitListenable: _profileVisitNotifier,
        ),
      ),
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final auth = context.read<AuthProvider>();
        final bookmarks = context.read<BookmarksProvider>();
        if (auth.isAuthenticated &&
            bookmarks.bookmarks.isEmpty &&
            !bookmarks.isLoading) {
          bookmarks.fetchBookmarks();
        }
        final userId = auth.currentUser?.id;
        if (auth.isAuthenticated && userId != null) {
          context.read<ApplyHistoryProvider>().loadForUser(userId);
          context.read<AiChatProvider>().loadForUser(userId);
          context.read<PreferencesProvider>().loadBannerForUser(userId);
          _initRealtimeNotifications(userId);
        }
      } catch (_) {
        // Safe no-op in isolated widget tests without AuthProvider/BookmarksProvider.
      }
    });
  }

  Future<void> _initRealtimeNotifications(int userId) async {
    try {
      _notificationsProvider = context.read<NotificationsProvider>();
      _matchingProvider = context.read<MatchingProvider>();
      _preferencesProvider = context.read<PreferencesProvider>();
      await _notificationsProvider!.loadForUser(userId);
      if (!mounted) return;

      _matchingProvider!.addListener(_onMatchingUpdated);
      _preferencesProvider!.addListener(_onPreferencesUpdated);
      _lastNotifEnabledPref = _preferencesProvider!.jobNotificationsEnabled;
      _lastIsKhmerPref = _preferencesProvider!.isKhmer;
      _onMatchingUpdated();

      await _notificationsProvider!.startRealtimeStream(
        onJobsUpdated: _refreshRealtimeFeeds,
        notificationsEnabled: _preferencesProvider!.jobNotificationsEnabled,
        isKhmer: _preferencesProvider!.isKhmer,
        userId: userId,
      );

      // Handle cold-launch notification tap safely after MainNavigationScreen mounts.
      final pendingPayload = _notificationsProvider!.consumePendingTapPayload();
      if (pendingPayload != null && mounted) {
        final match = _notificationsProvider!.findByPayload(pendingPayload);
        if (match != null) {
          _notificationsProvider!.markAsRead(match.id);
          if (match.job != null) {
            Navigator.pushNamed(
              context,
              AppRouter.jobDetail,
              arguments: match.job,
            );
            return;
          }
        }
        final jobId = int.tryParse(pendingPayload);
        if (jobId != null) {
          final fetched = await context.read<JobsProvider>().getJobDetail(jobId);
          if (mounted && fetched != null) {
            Navigator.pushNamed(context, AppRouter.jobDetail, arguments: fetched);
            return;
          }
        }
        if (mounted) {
          Navigator.pushNamed(context, AppRouter.notifications);
        }
      }
    } catch (_) {
      // Safe no-op in isolated widget tests.
    }
  }

  void _onPreferencesUpdated() {
    if (!mounted) return;
    final prefs = _preferencesProvider;
    final notifications = _notificationsProvider;
    if (prefs == null || notifications == null) return;

    final notifChanged = _lastNotifEnabledPref != prefs.jobNotificationsEnabled;
    final langChanged = _lastIsKhmerPref != prefs.isKhmer;
    if (!notifChanged && !langChanged) return;

    _lastNotifEnabledPref = prefs.jobNotificationsEnabled;
    _lastIsKhmerPref = prefs.isKhmer;

    try {
      final auth = context.read<AuthProvider>();
      final uid = auth.currentUser?.id;
      if (!auth.isAuthenticated || uid == null) return;
      if (prefs.jobNotificationsEnabled) {
        notifications.startRealtimeStream(
          onJobsUpdated: _refreshRealtimeFeeds,
          notificationsEnabled: true,
          isKhmer: prefs.isKhmer,
          userId: uid,
        );
      } else {
        notifications.stopRealtimeStream();
        notifications.syncBackgroundAlerts(
          enabled: false,
          isKhmer: prefs.isKhmer,
          userId: uid,
        );
      }
    } catch (_) {}
  }

  Future<void> _refreshRealtimeFeeds() async {
    if (!mounted) return;
    try {
      final auth = context.read<AuthProvider>();
      final prefs = context.read<PreferencesProvider>();
      final jobsProvider = context.read<JobsProvider>();
      if (!auth.isAuthenticated || !prefs.jobNotificationsEnabled) return;
      await _notificationsProvider?.mergeNativeNotifiedJobIds(
        userId: auth.currentUser?.id,
      );
      if (!mounted) return;
      await Future.wait([
        if (_matchingProvider != null)
          _matchingProvider!.fetchRecommendations(force: true),
        jobsProvider.refreshSilently(),
      ]);
    } catch (_) {}
  }

  void _onMatchingUpdated() {
    if (!mounted) return;
    final matching = _matchingProvider;
    final notifications = _notificationsProvider;
    if (matching == null || notifications == null) return;
    if (matching.recommendations.isEmpty) return;

    try {
      final auth = context.read<AuthProvider>();
      final prefs = context.read<PreferencesProvider>();
      notifications.processRecommendations(
        matching.recommendations,
        notificationsEnabled: prefs.jobNotificationsEnabled,
        isKhmer: prefs.isKhmer,
        userId: auth.currentUser?.id,
      );
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      try {
        context.read<LocationProvider>().startLiveTracking();
      } catch (_) {}
      try {
        final auth = context.read<AuthProvider>();
        final prefs = context.read<PreferencesProvider>();
        final uid = auth.currentUser?.id;
        if (auth.isAuthenticated && uid != null) {
          _notificationsProvider?.startRealtimeStream(
            onJobsUpdated: _refreshRealtimeFeeds,
            notificationsEnabled: prefs.jobNotificationsEnabled,
            isKhmer: prefs.isKhmer,
            userId: uid,
          );
          _refreshRealtimeFeeds();
        }
      } catch (_) {}
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      // Hand off to native iOS BGAppRefreshTask / Android JobScheduler while
      // backgrounded and pause live GPS so battery stays cool.
      _notificationsProvider?.stopRealtimeStream();
      try {
        context.read<LocationProvider>().stopLiveTracking();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _matchingProvider?.removeListener(_onMatchingUpdated);
    _preferencesProvider?.removeListener(_onPreferencesUpdated);
    _notificationsProvider?.stopRealtimeStream();
    _pageController.removeListener(_onPageScroll);
    _pageController.dispose();
    _profileVisitNotifier.dispose();
    super.dispose();
  }

  void _onPageScroll() {
    if (!_pageController.hasClients) return;
    final p = _pageController.page;
    if (p != null && (p - _pagePosition).abs() > 0.001) {
      setState(() => _pagePosition = p);
    }
  }

  void _selectTab(int index) {
    if (!_isNavBarVisible) {
      setState(() {
        _isNavBarVisible = true;
        _accumulatedScrollDelta = 0.0;
      });
    }
    if (index == _currentIndex) return;
    setState(() => _currentIndex = index);
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    // Only react to primary vertical scrolling (ignore horizontal chip/deck/PageView swipes)
    if (notification.metrics.axis != Axis.vertical) return false;

    final pixels = notification.metrics.pixels;
    final maxExtent = notification.metrics.maxScrollExtent;

    // Always reveal nav bar near the very top of the feed
    if (pixels <= 24) {
      _accumulatedScrollDelta = 0.0;
      if (!_isNavBarVisible) {
        setState(() => _isNavBarVisible = true);
      }
      return false;
    }

    // Ignore iOS rubber-band overscroll bounce at top or bottom
    if (pixels < 0 || pixels > maxExtent) return false;

    // Immediate response to user finger direction (UserScrollNotification)
    if (notification is UserScrollNotification) {
      if (notification.direction == ScrollDirection.reverse &&
          _isNavBarVisible) {
        _accumulatedScrollDelta = 0.0;
        setState(() => _isNavBarVisible = false);
      } else if (notification.direction == ScrollDirection.forward &&
          !_isNavBarVisible) {
        _accumulatedScrollDelta = 0.0;
        setState(() => _isNavBarVisible = true);
      }
      return false;
    }

    // Fallback for programmatic scrolls (e.g. Scroll-to-Top button)
    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0.0;
      if ((delta > 0 && _accumulatedScrollDelta < 0) ||
          (delta < 0 && _accumulatedScrollDelta > 0)) {
        _accumulatedScrollDelta = 0.0;
      }
      _accumulatedScrollDelta += delta;

      if (_accumulatedScrollDelta > _toggleThreshold && _isNavBarVisible) {
        _accumulatedScrollDelta = 0.0;
        setState(() => _isNavBarVisible = false);
      } else if (_accumulatedScrollDelta < -_toggleThreshold &&
          !_isNavBarVisible) {
        _accumulatedScrollDelta = 0.0;
        setState(() => _isNavBarVisible = true);
      }
    }
    return false;
  }

  int _savedCount(BuildContext context) {
    try {
      return context.watch<BookmarksProvider>().bookmarks.length;
    } catch (_) {
      return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 40.0;
    final showNavBar = _isNavBarVisible && !isKeyboardOpen;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    var isAuthedProfile = false;
    if (_currentIndex == 4) {
      try {
        isAuthedProfile = context.watch<AuthProvider>().isAuthenticated;
      } catch (_) {}
    }
    // Crisp black status bar icons in Light Mode (matching native iOS / Telegram),
    // white icons in Dark Mode or over the colored Profile hero banner.
    final overlayStyle = ((isDark || isAuthedProfile)
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark)
        .copyWith(statusBarColor: Colors.transparent);
    if (_lastOverlayStyle != overlayStyle) {
      _lastOverlayStyle = overlayStyle;
      SystemChrome.setSystemUIOverlayStyle(overlayStyle);
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: NavBarVisibilityScope(
        isVisible: showNavBar,
        child: Scaffold(
          extendBody: true,
          resizeToAvoidBottomInset: false,
          body: Stack(
            fit: StackFit.expand,
            children: [
              const SeasonAtmosphereBackdrop(),
              NotificationListener<ScrollNotification>(
                onNotification: _handleScrollNotification,
                child: PageView(
                  controller: _pageController,
                  physics: const BouncingScrollPhysics(),
                  onPageChanged: (index) {
                    if (index == 4 && _lastNotifiedPageIndex != 4) {
                      _profileVisitNotifier.value++;
                    }
                    _lastNotifiedPageIndex = index;
                    setState(() {
                      _currentIndex = index;
                      _isNavBarVisible = true;
                      _accumulatedScrollDelta = 0.0;
                    });
                  },
                  children: [
                    for (int i = 0; i < _screens.length; i++)
                      TickerMode(
                        enabled: _currentIndex == i ||
                            (_pagePosition - i).abs() < 0.95,
                        child: _screens[i],
                      ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: AnimatedNavBarShell(
                  isVisible: showNavBar,
                  currentIndex: _currentIndex,
                  pagePosition: _pagePosition,
                  onSelect: _selectTab,
                  savedCount: _savedCount(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
