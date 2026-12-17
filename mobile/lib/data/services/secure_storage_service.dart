import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../core/constants/app_constants.dart';

/// Secure token and session credentials storage using hardware-backed keystore/keychain.
class SecureStorageService {
  final FlutterSecureStorage _storage;

  SecureStorageService({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                resetOnError: true,
              ),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock,
              ),
            );

  /// Stores JWT bearer token securely.
  Future<void> saveToken(String token) async {
    await _storage.write(key: AppConstants.keyAccessToken, value: token);
  }

  /// Retrieves the current JWT bearer token if present.
  Future<String?> getToken() async {
    return await _storage.read(key: AppConstants.keyAccessToken);
  }

  /// Removes the stored JWT token.
  Future<void> deleteToken() async {
    await _storage.delete(key: AppConstants.keyAccessToken);
  }

  /// Stores authenticated user email.
  Future<void> saveUserEmail(String email) async {
    await _storage.write(key: AppConstants.keyUserEmail, value: email);
  }

  /// Retrieves user email.
  Future<String?> getUserEmail() async {
    return await _storage.read(key: AppConstants.keyUserEmail);
  }

  /// Stores authenticated user role.
  Future<void> saveUserRole(String role) async {
    await _storage.write(key: AppConstants.keyUserRole, value: role);
  }

  /// Retrieves user role.
  Future<String?> getUserRole() async {
    return await _storage.read(key: AppConstants.keyUserRole);
  }

  /// Stores optional maximum expected salary (USD/month) for range display.
  Future<void> saveExpectedSalaryMax(int userId, int? maxSalary) async {
    final key = 'jobmatch_expected_salary_max_$userId';
    if (maxSalary == null) {
      await _storage.delete(key: key);
    } else {
      await _storage.write(key: key, value: '$maxSalary');
    }
  }

  /// Retrieves stored maximum expected salary (USD/month) if present.
  Future<int?> getExpectedSalaryMax(int userId) async {
    final raw = await _storage.read(key: 'jobmatch_expected_salary_max_$userId');
    return raw != null ? int.tryParse(raw) : null;
  }

  /// Stores optional date of birth (YYYY-MM-DD) strictly per user.
  Future<void> saveBirthday(int userId, DateTime? birthday) async {
    final key = 'jobmatch_birthday_$userId';
    if (birthday == null) {
      await _storage.delete(key: key);
    } else {
      final y = birthday.year.toString().padLeft(4, '0');
      final m = birthday.month.toString().padLeft(2, '0');
      final d = birthday.day.toString().padLeft(2, '0');
      await _storage.write(key: key, value: '$y-$m-$d');
    }
  }

  /// Retrieves stored date of birth for the given user if present.
  Future<DateTime?> getBirthday(int userId) async {
    final raw = await _storage.read(key: 'jobmatch_birthday_$userId');
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  /// Stores optional short bio strictly per user.
  Future<void> saveBio(int userId, String? bio) async {
    final key = 'jobmatch_bio_$userId';
    final clean = bio?.trim() ?? '';
    if (clean.isEmpty) {
      await _storage.delete(key: key);
    } else {
      await _storage.write(key: key, value: clean);
    }
  }

  /// Retrieves stored short bio for the given user if present.
  Future<String?> getBio(int userId) async {
    final raw = await _storage.read(key: 'jobmatch_bio_$userId');
    if (raw == null || raw.trim().isEmpty) return null;
    return raw.trim();
  }

  /// Stores optional gender ('male' | 'female') strictly per user.
  Future<void> saveGender(int userId, String? gender) async {
    final key = 'jobmatch_gender_$userId';
    final clean = gender?.trim().toLowerCase() ?? '';
    if (clean.isEmpty) {
      await _storage.delete(key: key);
    } else {
      await _storage.write(key: key, value: clean);
    }
  }

  /// Retrieves stored gender for the given user if present.
  Future<String?> getGender(int userId) async {
    final raw = await _storage.read(key: 'jobmatch_gender_$userId');
    if (raw == null || raw.trim().isEmpty) return null;
    return raw.trim().toLowerCase();
  }

  /// Clears active session keys upon logout while preserving per-user local data.
  Future<void> clearAll() async {
    await _storage.delete(key: AppConstants.keyAccessToken);
    await _storage.delete(key: AppConstants.keyUserEmail);
    await _storage.delete(key: AppConstants.keyUserRole);
  }
}
