import '../../core/network/api_client.dart';
import '../models/user_model.dart';
import '../services/secure_storage_service.dart';
import '../services/social_oauth_service.dart';

/// Repository handling authentication, social OAuth, profile synchronization, and taxonomy queries.
class AuthRepository {
  final ApiClient _apiClient;
  final SecureStorageService _storageService;
  final SocialOAuthService _socialOAuthService;

  AuthRepository({
    ApiClient? apiClient,
    SecureStorageService? storageService,
    SocialOAuthService? socialOAuthService,
  })  : _apiClient = apiClient ?? ApiClient(),
        _storageService = storageService ?? SecureStorageService(),
        _socialOAuthService = socialOAuthService ?? SocialOAuthService();

  Future<UserModel> _persistLoginPayload(
    Map<String, dynamic> data, {
    String fallbackIdentifier = '',
  }) async {
    final token = data['access_token'] as String;
    final userData = data['user'] as Map<String, dynamic>;
    final user = UserModel.fromJson(userData);

    await _storageService.saveToken(token);
    await _storageService.saveUserEmail(
      user.email.isNotEmpty ? user.email : fallbackIdentifier,
    );
    await _storageService.saveUserRole(user.role);
    return user;
  }

  /// Logs in candidate with email or phone number & password, storing session token.
  Future<UserModel> login({
    required String identifier,
    required String password,
  }) async {
    final trimmed = identifier.trim();
    final response = await _apiClient.post(
      '/auth/login',
      body: {
        'identifier': trimmed,
        'password': password,
      },
      requiresAuth: false,
    );

    return _persistLoginPayload(
      response as Map<String, dynamic>,
      fallbackIdentifier: trimmed,
    );
  }

  /// Authenticates candidate via Google Sign-In SDK + backend ID token verification.
  Future<UserModel?> loginWithGoogle() async {
    final tokens = await _socialOAuthService.signInWithGoogle();
    if (tokens == null) return null;

    final response = await _apiClient.post(
      '/auth/social/google',
      body: {
        if (tokens.idToken != null) 'id_token': tokens.idToken,
        if (tokens.accessToken != null) 'access_token': tokens.accessToken,
      },
      requiresAuth: false,
    );
    return _persistLoginPayload(response as Map<String, dynamic>);
  }

  /// Authenticates candidate via Facebook SDK + backend Graph/OIDC verification.
  Future<UserModel?> loginWithFacebook() async {
    final accessToken = await _socialOAuthService.signInWithFacebook();
    if (accessToken == null || accessToken.isEmpty) return null;

    final response = await _apiClient.post(
      '/auth/social/facebook',
      body: {'access_token': accessToken},
      requiresAuth: false,
    );
    return _persistLoginPayload(response as Map<String, dynamic>);
  }

  /// Initiates a Telegram Bot deep-link sign-in session.
  Future<({String state, String botUrl, String botUsername})>
      startTelegramLogin() async {
    final response = await _apiClient.post(
      '/auth/social/telegram/start',
      body: const <String, dynamic>{},
      requiresAuth: false,
    ) as Map<String, dynamic>;

    return (
      state: response['state'] as String,
      botUrl: response['bot_url'] as String,
      botUsername: response['bot_username'] as String,
    );
  }

  /// Polls Telegram Bot sign-in state; returns [UserModel] once verified or `null` while pending.
  Future<({String status, UserModel? user})> pollTelegramLogin(
    String state,
  ) async {
    final response = await _apiClient.get(
      '/auth/social/telegram/status/$state',
      requiresAuth: false,
    ) as Map<String, dynamic>;

    final status = response['status'] as String? ?? 'pending';
    if (status == 'verified' && response['auth'] is Map<String, dynamic>) {
      final user = await _persistLoginPayload(
        response['auth'] as Map<String, dynamic>,
      );
      return (status: status, user: user);
    }
    return (status: status, user: null);
  }

  /// Registers a new candidate account with email, phone number, and password.
  Future<UserModel> register({
    required String email,
    required String password,
    String? fullName,
    String? phoneNumber,
  }) async {
    final trimmedName = fullName?.trim();
    final trimmedPhone = phoneNumber?.trim();
    final response = await _apiClient.post(
      '/auth/register',
      body: {
        if (trimmedName != null && trimmedName.isNotEmpty)
          'full_name': trimmedName,
        'email': email.trim(),
        if (trimmedPhone != null && trimmedPhone.isNotEmpty)
          'phone_number': trimmedPhone,
        'password': password,
      },
      requiresAuth: false,
    );

    final data = response as Map<String, dynamic>;
    final token = data['token'] as String;

    await _storageService.saveToken(token);
    await _storageService.saveUserEmail(data['email'] as String? ?? email);
    await _storageService.saveUserRole(data['role'] as String? ?? 'candidate');

    return UserModel.fromJson(data);
  }

  /// Requests a 6-digit password reset OTP for a registered email or phone number.
  Future<({String message, String? maskedEmail, int expiresInSeconds})>
      requestPasswordReset(String identifier) async {
    final response = await _apiClient.post(
      '/auth/password/forgot',
      body: {'identifier': identifier.trim()},
      requiresAuth: false,
    ) as Map<String, dynamic>;

    return (
      message: response['message'] as String? ??
          'If an account matches, a 6-digit reset code has been sent to your email.',
      maskedEmail: response['masked_email'] as String?,
      expiresInSeconds: response['expires_in_seconds'] as int? ?? 600,
    );
  }

  /// Pre-verifies a 6-digit password reset OTP before password entry.
  Future<bool> verifyResetOtp({
    required String identifier,
    required String code,
  }) async {
    final response = await _apiClient.post(
      '/auth/password/verify-otp',
      body: {
        'identifier': identifier.trim(),
        'code': code.trim(),
      },
      requiresAuth: false,
    ) as Map<String, dynamic>;

    return response['valid'] == true;
  }

  /// Verifies the 6-digit reset OTP and updates the candidate's password.
  Future<String> resetPassword({
    required String identifier,
    required String code,
    required String newPassword,
  }) async {
    final response = await _apiClient.post(
      '/auth/password/reset',
      body: {
        'identifier': identifier.trim(),
        'code': code.trim(),
        'new_password': newPassword,
      },
      requiresAuth: false,
    ) as Map<String, dynamic>;

    return response['message'] as String? ??
        'Password reset successfully. You can now log in.';
  }

  /// Authenticated password change for a signed-in user.
  Future<String> changePassword({
    String? currentPassword,
    required String newPassword,
  }) async {
    final response = await _apiClient.post(
      '/auth/password/change',
      body: {
        if (currentPassword != null && currentPassword.isNotEmpty)
          'current_password': currentPassword,
        'new_password': newPassword,
      },
      requiresAuth: true,
    ) as Map<String, dynamic>;

    return response['message'] as String? ?? 'Password updated successfully.';
  }

  /// Authenticated email and/or phone number update for a signed-in user.
  Future<UserModel> updateContact({
    String? email,
    String? phoneNumber,
    String? currentPassword,
  }) async {
    final cleanEmail = email?.trim();
    final cleanPhone = phoneNumber?.trim();
    final response = await _apiClient.put(
      '/auth/contact',
      body: {
        if (cleanEmail != null && cleanEmail.isNotEmpty) 'email': cleanEmail,
        if (cleanPhone != null && cleanPhone.isNotEmpty)
          'phone_number': cleanPhone,
        if (currentPassword != null && currentPassword.isNotEmpty)
          'current_password': currentPassword,
      },
      requiresAuth: true,
    ) as Map<String, dynamic>;

    final updated = UserModel.fromJson(response);
    if (updated.email.isNotEmpty) {
      await _storageService.saveUserEmail(updated.email);
    }
    return updated;
  }

  /// Clears stored JWT session credentials and third-party SDK caches.
  Future<void> logout() async {
    await _socialOAuthService.signOutAll();
    await _storageService.clearAll();
  }

  /// Checks if an active session exists.
  Future<bool> hasValidSession() async {
    final token = await _storageService.getToken();
    return token != null && token.isNotEmpty;
  }

  /// Retrieves the live authenticated user account (email, phone, role).
  Future<UserModel> getCurrentUser() async {
    final response = await _apiClient.get('/auth/me', requiresAuth: true);
    final user = UserModel.fromJson(response as Map<String, dynamic>);
    if (user.email.isNotEmpty) {
      await _storageService.saveUserEmail(user.email);
    }
    return user;
  }

  /// Retrieves the candidate profile.
  Future<ProfileModel> getProfile() async {
    final response = await _apiClient.get('/profile', requiresAuth: true);
    return ProfileModel.fromJson(response as Map<String, dynamic>);
  }

  /// Updates candidate profile attributes and skills.
  Future<ProfileModel> updateProfile(ProfileModel profile) async {
    final response = await _apiClient.put(
      '/profile',
      body: profile.toJson(),
      requiresAuth: true,
    );
    return ProfileModel.fromJson(response as Map<String, dynamic>);
  }

  /// Uploads a new profile avatar image (base64 JPEG/PNG/WEBP) in real time.
  Future<ProfileModel> uploadAvatar({
    required String imageBase64,
    String contentType = 'image/jpeg',
  }) async {
    final response = await _apiClient.post(
      '/profile/avatar',
      body: {
        'image_base64': imageBase64,
        'content_type': contentType,
      },
      requiresAuth: true,
    );
    return ProfileModel.fromJson(response as Map<String, dynamic>);
  }

  /// Removes the candidate's custom avatar photo and reverts to initials.
  Future<ProfileModel> removeAvatar() async {
    final response = await _apiClient.delete(
      '/profile/avatar',
      requiresAuth: true,
    );
    return ProfileModel.fromJson(response as Map<String, dynamic>);
  }

  /// Uploads a custom profile background banner image (base64 JPEG/PNG/WEBP).
  Future<ProfileModel> uploadBanner({
    required String imageBase64,
    String contentType = 'image/jpeg',
  }) async {
    final response = await _apiClient.post(
      '/profile/banner',
      body: {
        'image_base64': imageBase64,
        'content_type': contentType,
      },
      requiresAuth: true,
    );
    return ProfileModel.fromJson(response as Map<String, dynamic>);
  }

  /// Removes the candidate's custom profile background photo.
  Future<ProfileModel> removeBanner() async {
    final response = await _apiClient.delete(
      '/profile/banner',
      requiresAuth: true,
    );
    return ProfileModel.fromJson(response as Map<String, dynamic>);
  }

  /// Fetches available skills list for selection tags.
  Future<List<String>> getAvailableSkills() async {
    final response = await _apiClient.get('/skills', requiresAuth: false);
    if (response is List) {
      return response.map((item) => (item['name'] as String? ?? '')).where((s) => s.isNotEmpty).toList();
    }
    return [];
  }
}
