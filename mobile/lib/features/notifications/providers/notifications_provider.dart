import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../../data/models/app_notification.dart';
import '../../../data/models/job_model.dart';
import '../../../data/models/match_recommendation.dart';
import '../../../data/services/local_notification_service.dart';
import '../../../data/services/notification_storage.dart';

/// Real-time in-app notification state manager.
///
/// Tracks:
///   1. Instant application alerts (job title + company name) when applying.
///   2. High-score AI match alerts when new strong-fit jobs arrive via
///      initial load, pull-to-refresh, or live background polling.
///   3. Floating top slide-down alert banner + persistent Notification Center.
class NotificationsProvider extends ChangeNotifier {
  static const int highMatchThreshold = 68;
  static const Duration _bannerDuration = Duration(seconds: 5);

  final NotificationStorage _storage;
  final LocalNotificationService _localNotifications;

  List<AppNotification> _items = [];
  Set<int> _seenHighMatchJobIds = {};
  int? _loadedUserId;
  bool _isLoading = false;
  AppNotification? _activeBanner;
  Timer? _bannerTimer;
  Timer? _pollTimer;

  NotificationsProvider({
    NotificationStorage? storage,
    LocalNotificationService? localNotifications,
  })  : _storage = storage ?? NotificationStorage(),
        _localNotifications = localNotifications ?? LocalNotificationService();

  /// Initializes native iOS Notification Center & Android System Notifications.
  Future<void> initNativeNotifications({
    void Function(String? payload)? onTapPayload,
  }) async {
    await _localNotifications.init(onTapPayload: onTapPayload);
  }

  List<AppNotification> get items => List.unmodifiable(_items);
  bool get isLoading => _isLoading;
  int get unreadCount => _items.where((n) => !n.isRead).length;
  bool get hasUnread => unreadCount > 0;
  AppNotification? get activeBanner => _activeBanner;

  /// Loads stored notifications & already-notified match IDs for [userId].
  Future<void> loadForUser(int userId) async {
    if (_loadedUserId == userId && !_isLoading) return;
    _loadedUserId = userId;
    _isLoading = true;
    notifyListeners();

    try {
      final results = await Future.wait([
        _storage.loadItems(userId),
        _storage.loadSeenMatchJobIds(userId),
      ]);
      _items = results[0] as List<AppNotification>;
      _seenHighMatchJobIds = results[1] as Set<int>;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Starts periodic real-time checking while the user is signed in.
  void startRealtimePolling({
    required Future<void> Function() onPoll,
    Duration interval = const Duration(seconds: 45),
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

    // Rank highest-scoring unseen jobs first.
    final sorted = [...recommendations]
      ..sort((a, b) => b.matchScore.compareTo(a.matchScore));

    final unseenHigh = sorted
        .where(
          (r) =>
              r.matchScore.round() >= highMatchThreshold &&
              !_seenHighMatchJobIds.contains(r.job.id),
        )
        .toList();

    if (unseenHigh.isEmpty) return;

    // Cap batch alerts to top 2 so the user isn't flooded on first login,
    // while marking all current high-matches as seen.
    final toAlert = unseenHigh.take(2).toList();
    for (final rec in unseenHigh) {
      _seenHighMatchJobIds.add(rec.job.id);
    }

    AppNotification? bannerCandidate;
    final now = DateTime.now();

    for (var i = 0; i < toAlert.length; i++) {
      final rec = toAlert[i];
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

  /// Clears in-memory state on sign-out (stored per-user data remains safe).
  void clearMemory() {
    stopRealtimePolling();
    _bannerTimer?.cancel();
    _activeBanner = null;
    _items = [];
    _seenHighMatchJobIds = {};
    _loadedUserId = null;
    notifyListeners();
  }

  @override
  void dispose() {
    stopRealtimePolling();
    _bannerTimer?.cancel();
    super.dispose();
  }
}
