/// Global application configuration and environment settings.
class AppConfig {
  static const String appName = 'JobMatch';
  static const String appVersion = '1.0.0';

  static const String _defaultCloudApiBaseUrl =
      'https://jobmatch-api-dasu.onrender.com/api/v1';

  static const String _envApiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Resolves the API base URL from `--dart-define=API_BASE_URL` when provided,
  /// otherwise defaults to the live Render cloud backend so emulators and
  /// physical devices work 24/7 without running a local backend.
  static String get apiBaseUrl {
    if (_envApiBaseUrl.isNotEmpty) {
      return _envApiBaseUrl;
    }
    return _defaultCloudApiBaseUrl;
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
