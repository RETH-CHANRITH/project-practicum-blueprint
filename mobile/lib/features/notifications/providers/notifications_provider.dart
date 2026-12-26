import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../../data/models/app_notification.dart';
import '../../../data/models/job_model.dart';
import '../../../data/models/match_recommendation.dart';
import '../../../data/services/background_job_alert_service.dart';
import '../../../data/services/local_notification_service.dart';
import '../../../data/services/notification_storage.dart';
import '../../../data/services/realtime_events_service.dart';
import '../../../data/services/secure_storage_service.dart';

/// Real-time in-app, SSE, and native background notification state manager.
///
/// Tracks:
///   1. Instant application alerts (job title + company name) when applying.
///   2. Sub-second Server-Sent Events (`EP-46`) high-score AI match alerts
///      while the app is open, plus a low-power 3-minute safety fallback poll.
///   3. Native iOS (`BGAppRefreshTask`) & Android (`JobScheduler`) background
///      alerts so the phone notifies on the Lock Screen even when closed.
class NotificationsProvider extends ChangeNotifier {
  static const int highMatchThreshold = 68;
  static const Duration _bannerDuration = Duration(seconds: 5);
  static const Duration _fallbackPollInterval = Duration(minutes: 3);

  final NotificationStorage _storage;
  final LocalNotificationService _localNotifications;
  final RealtimeEventsService _realtimeEvents;
  final BackgroundJobAlertService _backgroundAlerts;
  final SecureStorageService _secureStorage;

  List<AppNotification> _items = [];
  Set<int> _seenHighMatchJobIds = {};
  final Set<int> _nativeDeliveredPendingInboxIds = {};
  int? _loadedUserId;
  Future<void>? _loadingFuture;
  bool _isLoading = false;
  bool _isRealtimeConnected = false;
  String? _pendingTapPayload;
  AppNotification? _activeBanner;
  Timer? _bannerTimer;
  Timer? _pollTimer;
  Timer? _sseDebounceTimer;

  NotificationsProvider({
    NotificationStorage? storage,
    LocalNotificationService? localNotifications,
    RealtimeEventsService? realtimeEvents,
    BackgroundJobAlertService? backgroundAlerts,
    SecureStorageService? secureStorage,
  })  : _storage = storage ?? NotificationStorage(),
        _localNotifications = localNotifications ?? LocalNotificationService(),
        _realtimeEvents = realtimeEvents ?? RealtimeEventsService(),
        _backgroundAlerts = backgroundAlerts ?? const BackgroundJobAlertService(),
        _secureStorage = secureStorage ?? SecureStorageService();

  /// Initializes native iOS Notification Center & Android System Notifications,
  /// capturing any cold-launch tap payload for safe navigation after Splash.
  Future<void> initNativeNotifications({
    void Function(String? payload)? onTapPayload,
  }) async {
    await _localNotifications.init(onTapPayload: onTapPayload);
    final launchPayload = await _localNotifications.getLaunchPayload();
    if (launchPayload != null && launchPayload.trim().isNotEmpty) {
      _pendingTapPayload = launchPayload.trim();
    }
  }

  /// Queues a tapped notification payload when the app is still on Splash,
  /// so [MainNavigationScreen] can navigate cleanly once authenticated.
  void queueTapPayload(String? payload) {
    final clean = payload?.trim();
    if (clean != null && clean.isNotEmpty) {
      _pendingTapPayload = clean;
    }
  }

  /// Consumes and clears any pending notification tap payload.
  String? consumePendingTapPayload() {
    final value = _pendingTapPayload;
    _pendingTapPayload = null;
    return value;
  }

  List<AppNotification> get items => List.unmodifiable(_items);
  bool get isLoading => _isLoading;
  bool get isUserLoaded => _loadedUserId != null;
  bool get isRealtimeConnected => _isRealtimeConnected;
  Set<int> get seenHighMatchJobIds => Set.unmodifiable(_seenHighMatchJobIds);
  int get unreadCount => _items.where((n) => !n.isRead).length;
  bool get hasUnread => unreadCount > 0;
  AppNotification? get activeBanner => _activeBanner;

  /// Loads stored notifications & already-notified match IDs for [userId].
  /// Safe against concurrent calls during app startup.
  Future<void> loadForUser(int userId) async {
    if (_loadedUserId == userId) {
      if (_loadingFuture != null) {
        await _loadingFuture;
      }
      return;
    }
    _loadedUserId = userId;
    _isLoading = true;
    notifyListeners();

    final future = () async {
      try {
        final results = await Future.wait([
          _storage.loadItems(userId),
          _storage.loadSeenMatchJobIds(userId),
          _backgroundAlerts.consumeNativeNotifiedJobIds(userId: userId),
        ]);
        if (_loadedUserId != userId) return;
        _items = results[0] as List<AppNotification>;
        final storedSeen = results[1] as Set<int>;
        final nativeSeen = results[2] as Set<int>;
        _seenHighMatchJobIds = {...storedSeen};
        // Queue natively-alerted job IDs so processRecommendations inserts them
        // into the in-app Notification Center WITHOUT buzzing a second time.
        final existingJobIds =
            _items.map((n) => n.job?.id).whereType<int>().toSet();
        for (final id in nativeSeen) {
          if (!existingJobIds.contains(id)) {
            _nativeDeliveredPendingInboxIds.add(id);
          } else {
            _seenHighMatchJobIds.add(id);
          }
        }
        if (nativeSeen.isNotEmpty) {
          await _storage.saveSeenMatchJobIds(
            userId,
            {..._seenHighMatchJobIds, ...nativeSeen},
          );
        }
      } finally {
        if (_loadedUserId == userId) {
          _isLoading = false;
          _loadingFuture = null;
          notifyListeners();
        }
      }
    }();
    _loadingFuture = future;
    await future;
  }

  /// Absorbs any job IDs already notified by the native OS background worker
  /// while the app was closed/minimized. They will be hydrated into the in-app
  /// Notification Center on the next recommendations sync without buzzing again.
  Future<void> mergeNativeNotifiedJobIds({int? userId}) async {
    final targetUserId = userId ?? _loadedUserId;
    if (targetUserId == null || targetUserId <= 0) return;
    final nativeSeen =
        await _backgroundAlerts.consumeNativeNotifiedJobIds(userId: targetUserId);
    if (nativeSeen.isEmpty) return;

    final existingJobIds =
        _items.map((n) => n.job?.id).whereType<int>().toSet();
    for (final id in nativeSeen) {
      if (!existingJobIds.contains(id)) {
        _nativeDeliveredPendingInboxIds.add(id);
      } else {
        _seenHighMatchJobIds.add(id);
      }
    }
    await _storage.saveSeenMatchJobIds(
      targetUserId,
      {..._seenHighMatchJobIds, ...nativeSeen},
    );
  }

  /// Syncs auth token, userId, preferences, and seen job IDs to the native OS
  /// background scheduler (iOS `BGAppRefreshTask` / Android `JobScheduler`).
  Future<void> syncBackgroundAlerts({
    required bool enabled,
    required bool isKhmer,
    int? userId,
  }) async {
    final targetUserId = userId ?? _loadedUserId;
    if (targetUserId == null || targetUserId <= 0) return;
    try {
      final token = await _secureStorage.getToken();
      if (token == null || token.trim().isEmpty) {
        await _backgroundAlerts.clearConfig();
        return;
      }
      await _backgroundAlerts.syncConfig(
        userId: targetUserId,
        token: token,
        enabled: enabled,
        isKhmer: isKhmer,
        seenJobIds: {
          ..._seenHighMatchJobIds,
          ..._nativeDeliveredPendingInboxIds,
        },
        threshold: highMatchThreshold,
      );
    } catch (_) {}
  }

  /// Connects the real-time SSE stream (`EP-46`) while in foreground, and
  /// starts a low-power safety fallback poll (3 minutes) in case the socket
  /// is interrupted.
  Future<void> startRealtimeStream({
    required Future<void> Function() onJobsUpdated,
    required bool notificationsEnabled,
    required bool isKhmer,
    int? userId,
    Duration fallbackInterval = _fallbackPollInterval,
  }) async {
    await syncBackgroundAlerts(
      enabled: notificationsEnabled,
      isKhmer: isKhmer,
      userId: userId,
    );

    if (!notificationsEnabled) {
      stopRealtimeStream();
      return;
    }

    try {
      final token = await _secureStorage.getToken();
      if (token != null && token.trim().isNotEmpty) {
        _realtimeEvents.connect(
          token: token,
          onJobsUpdated: (_) {
            // Debounce burst pipeline updates (e.g. 10 jobs saved in 1 second)
            // into a single smooth network refresh.
            _sseDebounceTimer?.cancel();
            _sseDebounceTimer = Timer(const Duration(milliseconds: 1200), () {
              onJobsUpdated();
            });
          },
          onConnectionChanged: (connected) {
            if (_isRealtimeConnected != connected) {
              _isRealtimeConnected = connected;
              notifyListeners();
            }
          },
        );
      }
    } catch (_) {}

    startRealtimePolling(
      onPoll: onJobsUpdated,
      interval: fallbackInterval,
    );
  }

  /// Pauses the foreground SSE connection & timer (e.g. when app enters
  /// background, where native iOS/Android background tasks take over).
  void stopRealtimeStream() {
    _sseDebounceTimer?.cancel();
    _sseDebounceTimer = null;
    _realtimeEvents.disconnect();
    _isRealtimeConnected = false;
    stopRealtimePolling();
  }

  /// Starts periodic real-time safety fallback checking while signed in.
  void startRealtimePolling({
    required Future<void> Function() onPoll,
    Duration interval = _fallbackPollInterval,
  }) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(interval, (_) {
      onPoll();
    });
  }

  /// Stops periodic background polling (e.g. on dispose or logout).
  void stopRealtimePolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// Immediately pushes a real-time notification when the user applies to a job.
  Future<void> notifyApplicationSubmitted(
    JobModel job, {
    required bool notificationsEnabled,
    required bool isKhmer,
    int? userId,
  }) async {
    final company = job.company.trim().isNotEmpty
        ? job.company.trim()
        : (isKhmer ? 'ក្រុមហ៊ុន' : 'the company');
    final notification = AppNotification(
      id: 'apply_${job.id}_${DateTime.now().millisecondsSinceEpoch}',
      type: AppNotificationType.applicationSubmitted,
      title: isKhmer ? 'បានដាក់ពាក្យដោយជោគជ័យ' : 'Application Submitted',
      message: isKhmer
          ? 'អ្នកបានដាក់ពាក្យសម្រាប់តួនាទី ${job.title} នៅ $company។'
          : 'You applied for ${job.title} at $company. Track it anytime in Apply History.',
      companyName: company,
      jobTitle: job.title,
      job: job,
      createdAt: DateTime.now(),
      isRead: false,
    );

    await _pushNotification(
      notification,
      showBanner: notificationsEnabled,
      userId: userId,
    );
  }

  /// Scans fresh AI recommendations and alerts the user in real time for any
  /// newly discovered high-score match (`>= 68%` or top strong fit).
  Future<void> processRecommendations(
    List<MatchRecommendation> recommendations, {
    required bool notificationsEnabled,
    required bool isKhmer,
    int? userId,
  }) async {
    if (recommendations.isEmpty) return;

    final targetUserId = userId ?? _loadedUserId;
    if (targetUserId != null && _loadedUserId != targetUserId) {
      await loadForUser(targetUserId);
    }

    // Rank highest-scoring unseen jobs first, plus any natively-delivered
    // Lock Screen alerts that still need to be hydrated into the in-app inbox.
    final sorted = [...recommendations]
      ..sort((a, b) => b.matchScore.compareTo(a.matchScore));

    final nativeHydrate = sorted
        .where((r) => _nativeDeliveredPendingInboxIds.contains(r.job.id))
        .toList();

    final unseenHigh = sorted
        .where(
          (r) =>
              r.matchScore.round() >= highMatchThreshold &&
              !_seenHighMatchJobIds.contains(r.job.id) &&
              !_nativeDeliveredPendingInboxIds.contains(r.job.id),
        )
        .toList();

    if (unseenHigh.isEmpty && nativeHydrate.isEmpty) return;

    // Cap fresh audible alerts to top 2 so the user isn't flooded on first login,
    // while marking all current high-matches as seen.
    final toAlert = unseenHigh.take(2).toList();
    for (final rec in unseenHigh) {
      _seenHighMatchJobIds.add(rec.job.id);
    }
    for (final rec in nativeHydrate) {
      _seenHighMatchJobIds.add(rec.job.id);
      _nativeDeliveredPendingInboxIds.remove(rec.job.id);
    }

    AppNotification? bannerCandidate;
    final now = DateTime.now();
    final existingJobIds =
        _items.map((n) => n.job?.id).whereType<int>().toSet();

    // 1. Silently add natively-delivered Lock Screen alerts to the in-app inbox
    //    (so the user sees them in NotificationsScreen without buzzing twice).
    for (var i = 0; i < nativeHydrate.length; i++) {
      final rec = nativeHydrate[i];
      if (existingJobIds.contains(rec.job.id)) continue;
      final pct = rec.matchScore.round().clamp(1, 100);
      final company = rec.job.company.trim().isNotEmpty
          ? rec.job.company.trim()
          : (isKhmer ? 'ក្រុមហ៊ុននៅកម្ពុជា' : 'Cambodia Employer');
      _items = [
        AppNotification(
          id: 'match_bg_${rec.job.id}_${now.millisecondsSinceEpoch}_$i',
          type: AppNotificationType.highMatchJob,
          title: isKhmer
              ? 'ការងារសមស្របខ្ពស់ • $pct%'
              : '$pct% Match • Strong Fit',
          message: isKhmer
              ? '${rec.job.title} នៅ $company សមស្របខ្លាំងនឹងជំនាញរបស់អ្នក!'
              : '${rec.job.title} at $company strongly fits your skills & profile.',
          companyName: company,
          jobTitle: rec.job.title,
          matchPercent: pct,
          job: rec.job,
          createdAt: now.subtract(Duration(seconds: i + 1)),
          isRead: false,
        ),
        ..._items,
      ];
      existingJobIds.add(rec.job.id);
    }

    // 2. Add & announce brand-new unseen high-score matches.
    for (var i = 0; i < toAlert.length; i++) {
      final rec = toAlert[i];
      if (existingJobIds.contains(rec.job.id)) continue;
      final pct = rec.matchScore.round().clamp(1, 100);
      final company = rec.job.company.trim().isNotEmpty
          ? rec.job.company.trim()
          : (isKhmer ? 'ក្រុមហ៊ុននៅកម្ពុជា' : 'Cambodia Employer');
      final notif = AppNotification(
        id: 'match_${rec.job.id}_${now.millisecondsSinceEpoch}_$i',
        type: AppNotificationType.highMatchJob,
        title: isKhmer
            ? 'ការងារសមស្របខ្ពស់ • $pct%'
            : '$pct% Match • Strong Fit',
        message: isKhmer
            ? '${rec.job.title} នៅ $company សមស្របខ្លាំងនឹងជំនាញរបស់អ្នក!'
            : '${rec.job.title} at $company strongly fits your skills & profile.',
        companyName: company,
        jobTitle: rec.job.title,
        matchPercent: pct,
        job: rec.job,
        createdAt: now.subtract(Duration(seconds: i)),
        isRead: false,
      );

      _items = [notif, ..._items];
      existingJobIds.add(rec.job.id);
      bannerCandidate ??= notif;
    }

    if (notificationsEnabled && bannerCandidate != null) {
      _showBanner(bannerCandidate);
    }
    notifyListeners();

    if (targetUserId != null) {
      _loadedUserId = targetUserId;
      await Future.wait([
        _storage.saveItems(targetUserId, _items),
        _storage.saveSeenMatchJobIds(targetUserId, _seenHighMatchJobIds),
      ]);
    }
    // Keep native background workers in sync with newly seen high-match IDs.
    await syncBackgroundAlerts(
      enabled: notificationsEnabled,
      isKhmer: isKhmer,
      userId: targetUserId,
    );
  }

  /// Displays a clean confirmation alert when the user enables live alerts.
  void showLiveAlertsEnabledBanner({required bool isKhmer}) {
    _showBanner(
      AppNotification(
        id: 'sys_live_${DateTime.now().millisecondsSinceEpoch}',
        type: AppNotificationType.system,
        title: isKhmer ? 'ការជូនដំណឹងផ្ទាល់បានបើក' : 'Real-Time Alerts Active',
        message: isKhmer
            ? 'អ្នកនឹងទទួលបានការជូនដំណឹងភ្លាមៗពេលដាក់ពាក្យ និងពេលមានការងារសមស្របខ្ពស់។'
            : 'You will get instant alerts for applications & high-match jobs.',
        createdAt: DateTime.now(),
        isRead: true,
      ),
    );
    notifyListeners();
  }

  Future<void> _pushNotification(
    AppNotification notification, {
    required bool showBanner,
    int? userId,
  }) async {
    final targetUserId = userId ?? _loadedUserId;
    _items = [notification, ..._items];
    if (showBanner) {
      _showBanner(notification);
    }
    notifyListeners();

    if (targetUserId != null) {
      _loadedUserId = targetUserId;
      await _storage.saveItems(targetUserId, _items);
    }
  }

  void _showBanner(AppNotification notification) {
    if (kIsWeb) {
      // Web has no native mobile OS notification bridge -> use in-app banner.
      _bannerTimer?.cancel();
      _activeBanner = notification;
      _bannerTimer = Timer(_bannerDuration, () {
        _activeBanner = null;
        notifyListeners();
      });
      return;
    }

    // On iOS / Android: deliver ONLY the clean native OS notification
    // (appears once at top + stays in iPhone Lock Screen / Notification Center,
    // with zero duplicate in-app banner overlapping it).
    _bannerTimer?.cancel();
    _activeBanner = null;
    _localNotifications.show(
      id: notification.id.hashCode,
      title: notification.title,
      body: notification.message,
      payload: notification.job?.id.toString() ?? notification.id,
    );
  }

  void dismissBanner() {
    _bannerTimer?.cancel();
    if (_activeBanner != null) {
      _activeBanner = null;
      notifyListeners();
    }
  }

  Future<void> markAsRead(String id) async {
    var changed = false;
    _items = _items.map((n) {
      if (n.id == id && !n.isRead) {
        changed = true;
        return n.copyWith(isRead: true);
      }
      return n;
    }).toList();
    if (!changed) return;
    notifyListeners();
    if (_loadedUserId != null) {
      await _storage.saveItems(_loadedUserId!, _items);
    }
  }

  Future<void> markAllAsRead() async {
    if (!hasUnread) return;
    _items = _items.map((n) => n.copyWith(isRead: true)).toList();
    notifyListeners();
    if (_loadedUserId != null) {
      await _storage.saveItems(_loadedUserId!, _items);
    }
  }

  Future<void> deleteNotification(String id) async {
    _items = _items.where((n) => n.id != id).toList();
    notifyListeners();
    if (_loadedUserId != null) {
      await _storage.saveItems(_loadedUserId!, _items);
    }
  }

  Future<void> restoreNotification(AppNotification item, {int index = 0}) async {
    if (_items.any((n) => n.id == item.id)) return;
    final next = [..._items];
    final clampedIndex = index.clamp(0, next.length);
    next.insert(clampedIndex, item);
    _items = next;
    notifyListeners();
    if (_loadedUserId != null) {
      await _storage.saveItems(_loadedUserId!, _items);
    }
  }

  Future<void> clearAll() async {
    _items = [];
    notifyListeners();
    if (_loadedUserId != null) {
      await _storage.saveItems(_loadedUserId!, _items);
    }
  }

  /// Finds a stored notification matching a native OS notification [payload]
  /// (either its job ID or notification ID).
  AppNotification? findByPayload(String? payload) {
    if (payload == null || payload.trim().isEmpty) return null;
    final clean = payload.trim();
    for (final item in _items) {
      if (item.id == clean || item.job?.id.toString() == clean) {
        return item;
      }
    }
    return null;
  }

  /// Clears in-memory state & native background credentials on sign-out
  /// (stored per-user notification history remains safe locally).
  void clearMemory() {
    stopRealtimeStream();
    _backgroundAlerts.clearConfig();
    _bannerTimer?.cancel();
    _activeBanner = null;
    _pendingTapPayload = null;
    _items = [];
    _seenHighMatchJobIds = {};
    _nativeDeliveredPendingInboxIds.clear();
    _loadedUserId = null;
    _loadingFuture = null;
    _isLoading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _sseDebounceTimer?.cancel();
    _realtimeEvents.dispose();
    stopRealtimePolling();
    _bannerTimer?.cancel();
    super.dispose();
  }
}
