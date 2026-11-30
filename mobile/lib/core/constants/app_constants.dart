/// Core app constants including storage keys and UI layout dimensions.
class AppConstants {
  // Secure Storage Keys
  static const String keyAccessToken = 'jobmatch_jwt_token';
  static const String keyUserEmail = 'jobmatch_user_email';
  static const String keyUserId = 'jobmatch_user_id';
  static const String keyUserRole = 'jobmatch_user_role';

  // Pagination defaults
  static const int defaultPageSize = 20;

  // Layout & Styling dimensions
  static const double radiusSmall = 8.0;
  static const double radiusMedium = 12.0;
  static const double radiusLarge = 16.0;
  static const double radiusFull = 999.0;

  static const double paddingSmall = 8.0;
  static const double paddingMedium = 16.0;
  static const double paddingLarge = 24.0;

  // Defaults
  static const String defaultLocation = 'Phnom Penh';
  static const String defaultCurrency = 'USD';
}
