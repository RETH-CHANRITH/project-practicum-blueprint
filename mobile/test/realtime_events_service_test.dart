import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:jobmatch_app/data/models/app_notification.dart';
import 'package:jobmatch_app/data/models/job_model.dart';
import 'package:jobmatch_app/data/models/match_recommendation.dart';
import 'package:jobmatch_app/data/services/background_job_alert_service.dart';
import 'package:jobmatch_app/data/services/local_notification_service.dart';
import 'package:jobmatch_app/data/services/notification_storage.dart';
import 'package:jobmatch_app/data/services/realtime_events_service.dart';
import 'package:jobmatch_app/features/notifications/providers/notifications_provider.dart';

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
      Set<int>.from(_seen[userId] ?? const <int>{});

  @override
  Future<void> saveSeenMatchJobIds(int userId, Set<int> ids) async {
    _seen[userId] = Set<int>.from(ids);
  }
}

class _FakeBackgroundAlerts extends BackgroundJobAlertService {
  final int ownerUserId;
  Set<int> pendingNativeIds;
  _FakeBackgroundAlerts({this.ownerUserId = 42, Set<int>? pendingNativeIds})
      : pendingNativeIds = pendingNativeIds ?? <int>{};

  @override
  Future<Set<int>> consumeNativeNotifiedJobIds({required int userId}) async {
    if (userId != ownerUserId) return const <int>{};
    final copy = Set<int>.from(pendingNativeIds);
    pendingNativeIds.clear();
    return copy;
  }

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
}

class _SpyLocalNotifications extends LocalNotificationService {
  final List<String> shownTitles = [];

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    shownTitles.add(title);
  }
}

class _FakeStreamingClient extends http.BaseClient {
  final int statusCode;
  final List<String> chunks;
  bool closed = false;
  http.BaseRequest? lastRequest;

  _FakeStreamingClient({
    required this.statusCode,
    required this.chunks,
  });

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    lastRequest = request;
    final controller = StreamController<List<int>>();
    Future<void>.microtask(() async {
      for (final chunk in chunks) {
        if (controller.isClosed) break;
        controller.add(utf8.encode(chunk));
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      if (!controller.isClosed) {
        await controller.close();
      }
    });
    return http.StreamedResponse(controller.stream, statusCode);
  }

  @override
  void close() {
    closed = true;
    super.close();
  }
}

void main() {
  group('SseFrameParser', () {
    test('parses chunked SSE frames across arbitrary boundaries', () {
      final parser = SseFrameParser();
      final first = parser.addChunk('id: 12\nevent: jobs_');
      expect(first, isEmpty);

      final second = parser.addChunk(
        'updated\ndata: {"type":"jobs_updated","summary":"2 new roles"}\n\n',
      );
      expect(second, hasLength(1));
      expect(second.first.event, 'jobs_updated');
      expect(second.first.id, '12');
      expect(second.first.data['summary'], '2 new roles');
    });

    test('ignores comment lines and parses multiple frames in one chunk', () {
      final parser = SseFrameParser();
      final events = parser.addChunk(
        ': keepalive\n\n'
        'event: connected\ndata: {"latest_job_id":968}\n\n'
        'event: heartbeat\ndata: {"latest_job_id":968}\n\n',
      );
      expect(events, hasLength(2));
      expect(events[0].event, 'connected');
      expect(events[0].data['latest_job_id'], 968);
      expect(events[1].event, 'heartbeat');
    });
  });

  group('RealtimeEventsService', () {
    test('connects with Bearer header and dispatches jobs_updated events', () async {
      final fakeClient = _FakeStreamingClient(
        statusCode: 200,
        chunks: [
          'event: connected\ndata: {"latest_job_id":968}\n\n',
          'event: jobs_updated\ndata: {"topic":"jobs","summary":"New Flutter Dev"}\n\n',
        ],
      );

      final received = <Map<String, dynamic>>[];
      final connectionStates = <bool>[];
      final completer = Completer<void>();

      final service = RealtimeEventsService(
        clientFactory: () => fakeClient,
        baseUrlProvider: () => 'https://jobmatchcambodia.app/api/v1',
      );

      service.connect(
        token: 'jwt_test_token',
        onJobsUpdated: (payload) {
          received.add(payload);
          if (!completer.isCompleted) completer.complete();
        },
        onConnectionChanged: connectionStates.add,
      );

      await completer.future.timeout(const Duration(seconds: 2));
      service.disconnect();

      expect(fakeClient.lastRequest?.url.toString(),
          'https://jobmatchcambodia.app/api/v1/events/stream');
      expect(fakeClient.lastRequest?.headers['Authorization'],
          'Bearer jwt_test_token');
      expect(received, hasLength(1));
      expect(received.first['summary'], 'New Flutter Dev');
      expect(connectionStates, contains(true));
      expect(fakeClient.closed, isTrue);
    });

    test('stops cleanly on 401 unauthorized without reconnecting', () async {
      final fakeClient = _FakeStreamingClient(statusCode: 401, chunks: const []);
      final service = RealtimeEventsService(
        clientFactory: () => fakeClient,
        baseUrlProvider: () => 'https://jobmatchcambodia.app/api/v1',
      );

      service.connect(
        token: 'expired_token',
        onJobsUpdated: (_) {},
      );

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(service.isRunning, isFalse);
      service.dispose();
    });
  });

  group('NotificationsProvider native background inbox hydration', () {
    test(
      'hydrates natively alerted Lock Screen jobs into in-app inbox without buzzing twice',
      () async {
        final storage = _InMemoryNotificationStorage();
        final bg = _FakeBackgroundAlerts(
          ownerUserId: 42,
          pendingNativeIds: {777},
        );
        final spyLocal = _SpyLocalNotifications();

        // A different user (99) MUST NOT consume user 42's native background IDs
        expect(await bg.consumeNativeNotifiedJobIds(userId: 99), isEmpty);
        expect(bg.pendingNativeIds, contains(777));

        final provider = NotificationsProvider(
          storage: storage,
          backgroundAlerts: bg,
          localNotifications: spyLocal,
        );

        await provider.loadForUser(42);

        final job777 = JobModel(
          id: 777,
          title: 'Senior Flutter Engineer',
          company: 'ABA Bank',
          location: 'Phnom Penh',
          experienceLevel: 'senior',
          jobType: 'full-time',
          source: 'LinkedIn',
          sourceUrl: 'https://example.com/777',
        );
        final rec777 = MatchRecommendation(
          job: job777,
          requiredSkillCoverage: 0.9,
          semanticSimilarity: 0.85,
          rankingScore: 0.88,
          matchScore: 88,
        );

        await provider.processRecommendations(
          [rec777],
          notificationsEnabled: true,
          isKhmer: false,
          userId: 42,
        );

        // Must appear inside NotificationsScreen inbox so user can open it
        expect(provider.items, hasLength(1));
        expect(provider.items.first.job?.id, 777);
        expect(provider.items.first.matchPercent, 88);
        // Must NOT buzz / show a duplicate OS notification!
        expect(spyLocal.shownTitles, isEmpty);

        // Now a brand-new job 888 arrives -> MUST show OS notification once
        final job888 = JobModel(
          id: 888,
          title: 'AI Backend Developer',
          company: 'Wing Bank',
          location: 'Phnom Penh',
          experienceLevel: 'mid',
          jobType: 'full-time',
          source: 'Telegram',
          sourceUrl: 'https://example.com/888',
        );
        final rec888 = MatchRecommendation(
          job: job888,
          requiredSkillCoverage: 0.8,
          semanticSimilarity: 0.8,
          rankingScore: 0.8,
          matchScore: 80,
        );

        await provider.processRecommendations(
          [rec777, rec888],
          notificationsEnabled: true,
          isKhmer: false,
          userId: 42,
        );

        expect(provider.items, hasLength(2));
        expect(provider.items.first.job?.id, 888);
        expect(spyLocal.shownTitles, hasLength(1));
        expect(spyLocal.shownTitles.first, contains('80%'));
      },
    );
  });
}
