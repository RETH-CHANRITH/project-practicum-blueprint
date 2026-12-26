import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../core/config/app_config.dart';

/// Platform-channel bridge to native iOS (`BGAppRefreshTask`) and Android
/// (`JobScheduler`) background job-alert workers.
///
/// Allows JobMatch Cambodia to check `GET /api/v1/recommendations` even when
/// the app is minimized or closed (100% free — works on Free Personal Apple ID
/// and Android without requiring a paid APNs/Apple Developer account) and post
/// real OS Lock Screen / Notification Center alerts for unseen high-match jobs.
class BackgroundJobAlertService {
  static const MethodChannel _channel =
      MethodChannel('com.jobmatch.app/background_alerts');

  const BackgroundJobAlertService();

  /// Syncs candidate auth token, user ID, notification toggle, language, and
  /// already-seen job IDs to the native OS background scheduler.
  Future<void> syncConfig({
    required int userId,
    required String token,
    required bool enabled,
    required bool isKhmer,
    required Set<int> seenJobIds,
    int threshold = 68,
    String? apiBaseUrl,
  }) async {
    if (kIsWeb) return;
    final cleanToken = token.trim();
    if (cleanToken.isEmpty || userId <= 0) {
      await clearConfig();
      return;
    }

    try {
      // Keep the most recent 250 seen IDs so native storage stays compact.
      final sortedSeen = seenJobIds.toList()..sort();
      final cappedSeen = sortedSeen.length > 250
          ? sortedSeen.sublist(sortedSeen.length - 250)
          : sortedSeen;

      await _channel.invokeMethod<void>('syncConfig', {
        'userId': userId,
        'apiBaseUrl': (apiBaseUrl ?? AppConfig.apiBaseUrl)
            .replaceAll(RegExp(r'/+$'), ''),
        'token': cleanToken,
        'enabled': enabled,
        'isKhmer': isKhmer,
        'threshold': threshold,
        'seenJobIds': cappedSeen,
      });
    } on MissingPluginException {
      // Safe no-op in headless widget tests or desktop targets.
    } catch (_) {}
  }

  /// Clears stored credentials from native Keychain / SharedPreferences and
  /// cancels all scheduled background refresh tasks immediately on sign-out.
  Future<void> clearConfig() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<void>('clearConfig');
    } on MissingPluginException {
      // Safe no-op in headless widget tests.
    } catch (_) {}
  }

  /// Retrieves & clears any job IDs that the native OS background worker
  /// already alerted on the Lock Screen for [userId] while the app was closed,
  /// preventing duplicate notifications when the user re-opens the app.
  Future<Set<int>> consumeNativeNotifiedJobIds({required int userId}) async {
    if (kIsWeb || userId <= 0) return const <int>{};
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'consumeNotifiedJobIds',
        {'userId': userId},
      );
      if (raw == null) return const <int>{};
      return raw
          .map((e) => e is int ? e : int.tryParse(e.toString()))
          .whereType<int>()
          .toSet();
    } on MissingPluginException {
      return const <int>{};
    } catch (_) {
      return const <int>{};
    }
  }
}
