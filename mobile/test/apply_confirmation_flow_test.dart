import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:jobmatch_app/core/theme/app_theme.dart';
import 'package:jobmatch_app/data/models/app_notification.dart';
import 'package:jobmatch_app/data/models/apply_history_item.dart';
import 'package:jobmatch_app/data/models/job_model.dart';
import 'package:jobmatch_app/data/repositories/jobs_repository.dart';
import 'package:jobmatch_app/data/services/apply_history_storage.dart';
import 'package:jobmatch_app/data/services/background_job_alert_service.dart';
import 'package:jobmatch_app/data/services/local_notification_service.dart';
import 'package:jobmatch_app/data/services/notification_storage.dart';
import 'package:jobmatch_app/data/services/realtime_events_service.dart';
import 'package:jobmatch_app/features/auth/providers/auth_provider.dart';
import 'package:jobmatch_app/features/bookmarks/providers/bookmarks_provider.dart';
import 'package:jobmatch_app/features/home/providers/jobs_provider.dart';
import 'package:jobmatch_app/features/jobs/screens/job_detail_screen.dart';
import 'package:jobmatch_app/features/jobs/widgets/apply_confirmation_dialog.dart';
import 'package:jobmatch_app/features/notifications/providers/notifications_provider.dart';
import 'package:jobmatch_app/features/profile/providers/apply_history_provider.dart';
import 'package:jobmatch_app/features/profile/providers/preferences_provider.dart';

class _InMemoryApplyHistoryStorage extends ApplyHistoryStorage {
  final Map<int, List<ApplyHistoryItem>> _store = {};

  @override
  Future<List<ApplyHistoryItem>> load(int userId) async =>
      List<ApplyHistoryItem>.from(_store[userId] ?? const []);

  @override
  Future<void> save(int userId, List<ApplyHistoryItem> items) async {
    _store[userId] = List<ApplyHistoryItem>.from(items);
  }
}

class _InMemoryNotificationStorage extends NotificationStorage {
  final Map<int, List<AppNotification>> _items = {};
  final Map<int, Set<int>> _seen = {};

  @override
  Future<List<AppNotification>> loadItems(int userId) async =>
      List<AppNotification>.from(_items[userId] ?? const []);

  @override
  Future<void> saveItems(int userId, List<AppNotification> items) async {
    _items[userId] = List<AppNotification>.from(items);
  }

  @override
  Future<Set<int>> loadSeenMatchJobIds(int userId) async =>
      Set<int>.from(_seen[userId] ?? const {});

  @override
  Future<void> saveSeenMatchJobIds(int userId, Set<int> ids) async {
    _seen[userId] = Set<int>.from(ids);
  }
}

class _NoOpLocalNotificationService extends LocalNotificationService {
  int showCount = 0;

  @override
  Future<void> init({void Function(String? payload)? onTapPayload}) async {}

  @override
  Future<String?> getLaunchPayload() async => null;

  @override
  Future<void> requestPermissions() async {}

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    showCount++;
  }
}

class _NoOpBackgroundJobAlertService extends BackgroundJobAlertService {
  const _NoOpBackgroundJobAlertService();

  @override
  Future<void> syncConfig({
    required int userId,
    required String token,
    required bool enabled,
    required bool isKhmer,
    required Set<int> seenJobIds,
    int threshold = 68,
    String? apiBaseUrl,
  }) async {}

  @override
  Future<void> clearConfig() async {}

  @override
  Future<Set<int>> consumeNativeNotifiedJobIds({required int userId}) async =>
      const <int>{};
}

class _StubJobsRepository extends JobsRepository {
  final JobModel job;
  _StubJobsRepository(this.job);

  @override
  Future<JobModel> getJobDetail(int jobId) async => job;
}

JobModel _sampleJob() => JobModel(
      id: 901,
      title: 'Senior Flutter Engineer',
      company: 'ABA Bank Cambodia',
      location: 'Phnom Penh',
      experienceLevel: 'Mid-Level',
      jobType: 'Full-Time',
      source: 'Asean-Works',
      sourceUrl: 'https://example.com/jobs/901',
      applicationUrl: 'https://example.com/jobs/901/apply',
      description: 'Build reliable mobile apps for Cambodia.',
      skills: const ['Flutter', 'Dart'],
    );

void main() {
  testWidgets(
    'Apply Now asks for confirmation on return; Just Viewing does not record or alert, Yes records & alerts',
    (tester) async {
      final job = _sampleJob();
      final applyHistory = ApplyHistoryProvider(
        storage: _InMemoryApplyHistoryStorage(),
      );
      final localNotif = _NoOpLocalNotificationService();
      final notifications = NotificationsProvider(
        storage: _InMemoryNotificationStorage(),
        localNotifications: localNotif,
        realtimeEvents: RealtimeEventsService(),
        backgroundAlerts: const _NoOpBackgroundJobAlertService(),
      );
      final jobsProvider = JobsProvider(jobsRepository: _StubJobsRepository(job));
      final launchedUrls = <Uri>[];

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthProvider()),
            ChangeNotifierProvider(create: (_) => BookmarksProvider()),
            ChangeNotifierProvider(create: (_) => PreferencesProvider()),
            ChangeNotifierProvider.value(value: jobsProvider),
            ChangeNotifierProvider.value(value: applyHistory),
            ChangeNotifierProvider.value(value: notifications),
          ],
          child: MaterialApp(
            theme: AppTheme.light(const Color(0xFF0A66C2)),
            home: JobDetailScreen(
              job: job,
              externalUrlLauncher: (uri) async {
                launchedUrls.add(uri);
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      // 1. Tap Apply Now -> opens external URL, does NOT immediately alert or record.
      await tester.tap(find.text('Apply Now'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(launchedUrls.length, 1);
      expect(applyHistory.items, isEmpty);
      expect(notifications.items, isEmpty);
      expect(localNotif.showCount, 0);

      // 2. Simulate user leaving to Safari/Chrome and returning to JobMatch.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(ApplyConfirmationDialog), findsOneWidget);
      expect(find.text('Did you apply to this job?'), findsOneWidget);

      // 3. User says "No, Just Viewing" -> zero apply record, zero alert.
      await tester.tap(find.text('No, Just Viewing'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      expect(find.byType(ApplyConfirmationDialog), findsNothing);
      expect(applyHistory.items, isEmpty);
      expect(notifications.items, isEmpty);
      expect(localNotif.showCount, 0);
      expect(find.text('Apply Now'), findsOneWidget);

      // 4. User taps Apply Now again, returns, and confirms "Yes, I Applied".
      await tester.tap(find.text('Apply Now'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(launchedUrls.length, 2);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(ApplyConfirmationDialog), findsOneWidget);

      await tester.tap(find.text('Yes, I Applied'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      expect(find.byType(ApplyConfirmationDialog), findsNothing);
      expect(applyHistory.hasApplied(job.id), isTrue);
      expect(applyHistory.items.length, 1);
      expect(notifications.items.length, 1);
      expect(
        notifications.items.first.type,
        AppNotificationType.applicationSubmitted,
      );
      expect(localNotif.showCount, 1);
      expect(find.text('Applied'), findsOneWidget);

      // 5. Tapping Applied again re-opens the link without nagging again.
      await tester.tap(find.text('Applied'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(launchedUrls.length, 3);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(ApplyConfirmationDialog), findsNothing);
    },
  );

  test(
    'ApplyHistoryProvider & NotificationsProvider isolate confirmed applications strictly per userId',
    () async {
      final job = _sampleJob();
      final historyStorage = _InMemoryApplyHistoryStorage();
      final notifStorage = _InMemoryNotificationStorage();
      final history = ApplyHistoryProvider(storage: historyStorage);
      final notifications = NotificationsProvider(
        storage: notifStorage,
        localNotifications: _NoOpLocalNotificationService(),
        realtimeEvents: RealtimeEventsService(),
        backgroundAlerts: const _NoOpBackgroundJobAlertService(),
      );

      // User 101 confirms an application
      await history.loadForUser(101);
      await notifications.loadForUser(101);
      await history.recordApplication(job, userId: 101);
      await notifications.notifyApplicationSubmitted(
        job,
        notificationsEnabled: true,
        isKhmer: false,
        userId: 101,
      );
      expect(history.hasApplied(job.id), isTrue);
      expect(notifications.items.length, 1);

      // Switch to User 202 -> must see zero items from User 101
      await history.loadForUser(202);
      await notifications.loadForUser(202);
      expect(history.hasApplied(job.id), isFalse);
      expect(history.items, isEmpty);
      expect(notifications.items, isEmpty);

      // Switch back to User 101 -> confirmed application & alert are intact
      await history.loadForUser(101);
      await notifications.loadForUser(101);
      expect(history.hasApplied(job.id), isTrue);
      expect(notifications.items.length, 1);
    },
  );
}
