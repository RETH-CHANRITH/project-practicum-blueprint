import 'package:flutter/foundation.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../data/models/user_model.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/services/background_job_alert_service.dart';

/// State management for authentication, session restoration, and candidate profile.
class AuthProvider extends ChangeNotifier {
  final AuthRepository _authRepository;

  UserModel? _currentUser;
  ProfileModel? _currentProfile;
  List<String> _availableSkills = [];

  bool _isLoading = false;
  bool _isInitialized = false;
  String? _errorMessage;
  String? _recoveredIdentifier;

  AuthProvider({AuthRepository? authRepository})
      : _authRepository = authRepository ?? AuthRepository();

  // Getters
  UserModel? get currentUser => _currentUser;
  ProfileModel? get currentProfile => _currentProfile;
  List<String> get availableSkills => _availableSkills;
  bool get isAuthenticated => _currentUser != null;
  bool get needsProfileSetup =>
      isAuthenticated &&
      (_currentProfile == null || _currentProfile!.skills.isEmpty);
  bool get isLoading => _isLoading;
  bool get isInitialized => _isInitialized;
  String? get errorMessage => _errorMessage;

  /// Temporarily stores a recovered email/phone for pre-filling LoginScreen.
  void setRecoveredIdentifier(String identifier) {
    final trimmed = identifier.trim();
    _recoveredIdentifier = trimmed.isNotEmpty ? trimmed : null;
  }

  /// Reads and clears the recently recovered email/phone identifier.
  String? consumeRecoveredIdentifier() {
    final value = _recoveredIdentifier;
    _recoveredIdentifier = null;
    return value;
  }

  /// Checks if stored token exists and restores user session.
  Future<bool> checkSession() async {
    _setLoading(true);
    _clearError();

    try {
      final hasSession = await _authRepository.hasValidSession();
      if (hasSession) {
        _currentProfile = await _authRepository.getProfile();
        try {
          _currentUser = await _authRepository.getCurrentUser();
        } catch (_) {
          _currentUser = UserModel(
            id: _currentProfile!.userId,
            email: '',
            role: 'candidate',
          );
        }
        await fetchAvailableSkills();
        _isInitialized = true;
        notifyListeners();
        return true;
      }
    } catch (_) {
      // Token expired or invalid
      await _authRepository.logout();
      await const BackgroundJobAlertService().clearConfig();
      _currentUser = null;
      _currentProfile = null;
    } finally {
      _isInitialized = true;
      _setLoading(false);
    }
    return false;
  }

  Future<void> _hydrateSession(UserModel user) async {
    _currentUser = user;
    _currentProfile = null;
    try {
      _currentProfile = await _authRepository.getProfile();
      await fetchAvailableSkills();
    } catch (_) {}
    notifyListeners();
  }

  /// Candidate login via email or phone number.
  Future<bool> login(String identifier, String password) async {
    _setLoading(true);
    _clearError();

    try {
      final user = await _authRepository.login(
        identifier: identifier,
        password: password,
      );
      await _hydrateSession(user);
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'An unexpected error occurred during login.';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Candidate sign-in via Google OAuth. Returns `true` on success, `false` if cancelled/errored.
  Future<bool> loginWithGoogle() async {
    _setLoading(true);
    _clearError();

    try {
      final user = await _authRepository.loginWithGoogle();
      if (user == null) return false;
      await _hydrateSession(user);
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      if (kDebugMode) debugPrint('Google sign-in error: $e');
      _errorMessage = 'Google sign-in failed. Please try again.';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Candidate sign-in via Facebook OAuth. Returns `true` on success, `false` if cancelled/errored.
  Future<bool> loginWithFacebook() async {
    _setLoading(true);
    _clearError();

    try {
      final user = await _authRepository.loginWithFacebook();
      if (user == null) return false;
      await _hydrateSession(user);
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      if (kDebugMode) debugPrint('Facebook sign-in error: $e');
      _errorMessage = 'Facebook sign-in failed. Please try again.';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Starts Telegram Bot deep-link login session.
  Future<({String state, String botUrl, String botUsername})?>
      startTelegramLogin() async {
    _clearError();
    try {
      return await _authRepository.startTelegramLogin();
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return null;
    } catch (_) {
      _errorMessage = 'Could not start Telegram login. Please try again.';
      return null;
    }
  }

  /// Polls Telegram Bot verification and hydrates session once confirmed.
  Future<String> pollTelegramLogin(String state) async {
    try {
      final res = await _authRepository.pollTelegramLogin(state);
      if (res.status == 'verified' && res.user != null) {
        await _hydrateSession(res.user!);
      }
      return res.status;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return 'error';
    } catch (_) {
      return 'pending';
    }
  }

  /// Candidate registration with email, phone number, and password.
  Future<bool> register(
    String email,
    String password, {
    String? fullName,
    String? phoneNumber,
  }) async {
    _setLoading(true);
    _clearError();

    try {
      final user = await _authRepository.register(
        email: email,
        password: password,
        fullName: fullName,
        phoneNumber: phoneNumber,
      );
      await _hydrateSession(user);
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'An unexpected error occurred during registration.';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Requests a 6-digit Email OTP to reset a forgotten password.
  Future<({String message, String? maskedEmail, int expiresInSeconds})?>
      requestPasswordReset(String identifier) async {
    _setLoading(true);
    _clearError();

    try {
      return await _authRepository.requestPasswordReset(identifier);
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return null;
    } catch (_) {
      _errorMessage =
          'Could not send password reset code. Please check your connection.';
      return null;
    } finally {
      _setLoading(false);
    }
  }

  /// Pre-verifies the 6-digit reset OTP before transitioning to password entry.
  Future<bool> verifyResetOtp({
    required String identifier,
    required String code,
  }) async {
    _setLoading(true);
    _clearError();

    try {
      return await _authRepository.verifyResetOtp(
        identifier: identifier,
        code: code,
      );
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage =
          'Could not verify code. Please check your connection and try again.';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Verifies the reset OTP and sets a new account password.
  Future<String?> resetPassword({
    required String identifier,
    required String code,
    required String newPassword,
  }) async {
    _setLoading(true);
    _clearError();

    try {
      return await _authRepository.resetPassword(
        identifier: identifier,
        code: code,
        newPassword: newPassword,
      );
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return null;
    } catch (_) {
      _errorMessage =
          'Could not reset password. Please check your connection and try again.';
      return null;
    } finally {
      _setLoading(false);
    }
  }

  /// Changes the password for the currently signed-in account.
  Future<String?> changePassword({
    String? currentPassword,
    required String newPassword,
  }) async {
    _setLoading(true);
    _clearError();

    try {
      return await _authRepository.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return null;
    } catch (_) {
      _errorMessage = 'Could not update password. Please try again.';
      return null;
    } finally {
      _setLoading(false);
    }
  }

  /// Updates the email and/or phone number for the currently signed-in account.
  Future<bool> updateContact({
    String? email,
    String? phoneNumber,
    String? currentPassword,
  }) async {
    _setLoading(true);
    _clearError();

    try {
      _currentUser = await _authRepository.updateContact(
        email: email,
        phoneNumber: phoneNumber,
        currentPassword: currentPassword,
      );
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage = 'Could not update contact info. Please try again.';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Logs candidate out and clears state + native background alert credentials.
  Future<void> logout() async {
    await _authRepository.logout();
    await const BackgroundJobAlertService().clearConfig();
    _currentUser = null;
    _currentProfile = null;
    _clearError();
    notifyListeners();
  }

  /// Refreshes candidate profile data.
  Future<void> fetchProfile() async {
    try {
      _currentProfile = await _authRepository.getProfile();
      notifyListeners();
    } catch (e) {
      if (kDebugMode) print('Failed to fetch profile: $e');
    }
  }

  /// Updates candidate profile attributes.
  Future<bool> updateProfile(ProfileModel updated) async {
    _setLoading(true);
    _clearError();

    try {
      _currentProfile = await _authRepository.updateProfile(updated);
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'Failed to update profile.';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Uploads a new profile photo and updates the UI immediately in real time.
  Future<bool> uploadAvatar({
    required String imageBase64,
    String contentType = 'image/jpeg',
  }) async {
    _clearError();
    try {
      _currentProfile = await _authRepository.uploadAvatar(
        imageBase64: imageBase64,
        contentType: contentType,
      );
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (_) {
      _errorMessage = 'Could not upload profile photo. Please try again.';
      notifyListeners();
      return false;
    }
  }

  /// Removes the custom profile photo and reverts to initials immediately.
  Future<bool> removeAvatar() async {
    _clearError();
    try {
      _currentProfile = await _authRepository.removeAvatar();
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (_) {
      _errorMessage = 'Could not remove profile photo.';
      notifyListeners();
      return false;
    }
  }

  /// Uploads a custom profile background banner photo to PostgreSQL/server.
  Future<bool> uploadBanner({
    required String imageBase64,
    String contentType = 'image/jpeg',
  }) async {
    try {
      _currentProfile = await _authRepository.uploadBanner(
        imageBase64: imageBase64,
        contentType: contentType,
      );
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Removes the custom profile background photo from PostgreSQL/server.
  Future<bool> removeBanner() async {
    try {
      _currentProfile = await _authRepository.removeBanner();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Fetches system skills taxonomy.
  Future<void> fetchAvailableSkills() async {
    try {
      _availableSkills = await _authRepository.getAvailableSkills();
      notifyListeners();
    } catch (e) {
      if (kDebugMode) print('Failed to fetch skills taxonomy: $e');
    }
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _clearError() {
    _errorMessage = null;
  }
}
