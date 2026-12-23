import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../../bookmarks/screens/bookmarks_screen.dart';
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
  final ValueNotifier<int> _profileVisitNotifier = ValueNotifier<int>(0);
  int _lastNotifiedPageIndex = 0;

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
      await _notificationsProvider!.loadForUser(userId);
      if (!mounted) return;

      _matchingProvider!.addListener(_onMatchingUpdated);
      _onMatchingUpdated();

      _notificationsProvider!.startRealtimePolling(
        onPoll: _pollHighMatchJobs,
      );
    } catch (_) {
      // Safe no-op in isolated widget tests.
    }
  }

  Future<void> _pollHighMatchJobs() async {
    if (!mounted) return;
    try {
      final auth = context.read<AuthProvider>();
      final prefs = context.read<PreferencesProvider>();
      if (!auth.isAuthenticated || !prefs.jobNotificationsEnabled) return;
      await _matchingProvider?.fetchRecommendations();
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
      _pollHighMatchJobs();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _matchingProvider?.removeListener(_onMatchingUpdated);
    _notificationsProvider?.stopRealtimePolling();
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

    return NavBarVisibilityScope(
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
                children: _screens,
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
    );
  }
}
