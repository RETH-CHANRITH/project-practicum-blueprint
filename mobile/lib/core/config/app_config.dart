import 'package:flutter/foundation.dart';
import 'dart:io' show Platform;

/// Global application configuration and environment settings.
class AppConfig {
  static const String appName = 'JobMatch Cambodia';
  static const String appVersion = '1.0.0';

  static const String _envApiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Dynamically resolves the API base URL based on optional `--dart-define=API_BASE_URL`
  /// or the runtime platform:
  /// - Web / Chrome: http://localhost:8000/api/v1
  /// - Android Emulator: http://10.0.2.2:8000/api/v1 (10.0.2.2 bridges to host machine)
  /// - iOS Simulator / macOS / Localhost: http://127.0.0.1:8000/api/v1
  static String get apiBaseUrl {
    if (_envApiBaseUrl.isNotEmpty) {
      return _envApiBaseUrl;
    }
    if (kIsWeb) {
      return 'http://localhost:8000/api/v1';
    }
    if (Platform.isAndroid) {
      return 'http://10.0.2.2:8000/api/v1';
    }
    return 'http://127.0.0.1:8000/api/v1';
  }

  // Social OAuth client IDs (public identifiers, overridable via --dart-define)
  static const String googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue:
        '214150574448-c8qkbvtguai7ulv6r850rbl90v0lf1pg.apps.googleusercontent.com',
  );
  static const String googleIosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
    defaultValue:
        '214150574448-6kgpp0uvah0v8sstn2ekokn5819si81j.apps.googleusercontent.com',
  );

  // HTTP Timeouts (30s accommodates cold-start MiniLM embedding initialization)
  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration receiveTimeout = Duration(seconds: 30);
}
