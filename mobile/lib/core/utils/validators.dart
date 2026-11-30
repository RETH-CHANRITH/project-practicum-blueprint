/// Reusable form input validation rules.
class Validators {
  /// Validates email address format.
  static String? validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Email is required';
    }
    final emailRegex = RegExp(
      r'^[a-zA-Z0-9.!#$%&’*+/=?^_`{|}~-]+@[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)+$',
    );
    if (!emailRegex.hasMatch(value.trim())) {
      return 'Please enter a valid email address';
    }
    return null;
  }

  /// Validates Cambodian or international phone numbers (`012 345 678` or `+85512345678`).
  static String? validatePhone(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Phone number is required';
    }
    const khmerDigits = '០១២៣៤៥៦៧៨៩';
    var cleaned = value.trim();
    for (int i = 0; i < 10; i++) {
      cleaned = cleaned.replaceAll(khmerDigits[i], '$i');
    }
    final digitsOnly = cleaned.replaceAll(RegExp(r'[\s\-\(\)\.]'), '');
    if (!RegExp(r'^\+?[0-9]{8,15}$').hasMatch(digitsOnly)) {
      return 'Please enter a valid phone number (e.g. 012 345 678)';
    }
    return null;
  }

  /// Validates a login identifier accepting either an email address or phone number.
  static String? validateEmailOrPhone(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Email or phone number is required';
    }
    if (value.contains('@')) {
      return validateEmail(value);
    }
    return validatePhone(value);
  }

  /// Validates password (minimum 8 characters required by FastAPI backend).
  static String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required';
    }
    if (value.length < 8) {
      return 'Password must be at least 8 characters long';
    }
    return null;
  }

  /// Validates confirmation password matches original.
  static String? validateConfirmPassword(String? value, String password) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your password';
    }
    if (value != password) {
      return 'Passwords do not match';
    }
    return null;
  }

  /// Validates generic required non-empty string.
  static String? validateRequired(String? value, [String fieldName = 'Field']) {
    if (value == null || value.trim().isEmpty) {
      return '$fieldName is required';
    }
    return null;
  }

  /// Validates a 6-digit numeric OTP verification code.
  static String? validateOtpCode(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Verification code is required';
    }
    if (!RegExp(r'^\d{6}$').hasMatch(trimmed)) {
      return 'Enter the 6-digit verification code';
    }
    return null;
  }
}
