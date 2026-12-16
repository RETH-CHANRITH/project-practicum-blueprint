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

  /// Clears all session keys upon logout.
  Future<void> clearAll() async {
    await _storage.deleteAll();
  }
}
