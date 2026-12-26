import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Native iOS (Notification Center / Lock Screen) & Android (Heads-Up / Shade)
/// local notification bridge for JobMatch Cambodia.
class LocalNotificationService {
  static const String _channelId = 'jobmatch_realtime_alerts';
  static const String _channelName = 'JobMatch Alerts';
  static const String _channelDescription =
      'Real-time notifications for job applications and high-score AI matches.';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  void Function(String? payload)? _onTapPayload;

  LocalNotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// Initializes native notification channels and requests OS permissions
  /// on iOS and Android 13+. Safe no-op in headless widget tests.
  Future<void> init({void Function(String? payload)? onTapPayload}) async {
    _onTapPayload = onTapPayload;
    if (_initialized || kIsWeb) return;

    try {
      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
        defaultPresentAlert: true,
        defaultPresentBanner: true,
        defaultPresentList: true,
        defaultPresentSound: true,
        defaultPresentBadge: true,
      );
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
      );

      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          _onTapPayload?.call(response.payload);
        },
      );
      _initialized = true;
      await requestPermissions();
    } catch (_) {
      // Safe no-op in headless widget tests without platform channels.
    }
  }

  /// Returns the notification payload if the app was cold-launched by tapping
  /// a Lock Screen / Notification Center banner, or `null` otherwise.
  Future<String?> getLaunchPayload() async {
    if (kIsWeb) return null;
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp == true) {
        return details?.notificationResponse?.payload;
      }
    } catch (_) {}
    return null;
  }

  /// Explicitly requests iOS & Android 13+ notification permissions.
  Future<void> requestPermissions() async {
    if (kIsWeb) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {}
  }

  /// Displays a real native OS notification (iOS Notification Center + Lock
  /// Screen banner / Android Heads-Up + Status Bar) with sound & app icon.
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (kIsWeb) return;
    if (!_initialized) {
      await init(onTapPayload: _onTapPayload);
    }
    if (!_initialized) return;

    try {
      const androidDetails = AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
        icon: '@mipmap/ic_launcher',
      );
      const darwinDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentList: true,
        presentSound: true,
        presentBadge: true,
        interruptionLevel: InterruptionLevel.active,
      );
      const details = NotificationDetails(
        android: androidDetails,
        iOS: darwinDetails,
        macOS: darwinDetails,
      );

      await _plugin.show(
        id: id & 0x7FFFFFFF,
        title: title,
        body: body,
        notificationDetails: details,
        payload: payload,
      );
    } catch (_) {
      // Safe no-op if platform channel unavailable.
    }
  }
}
