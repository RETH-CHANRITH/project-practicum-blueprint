import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../core/config/app_config.dart';

/// Tokens returned by native Google Sign-In before backend verification.
class GoogleAuthTokens {
  final String? idToken;
  final String? accessToken;

  const GoogleAuthTokens({this.idToken, this.accessToken});
}

/// Thin wrapper around native Google Sign-In and Facebook Login SDKs.
class SocialOAuthService {
  bool _googleInitialized = false;

  Future<void> _ensureGoogleInitialized() async {
    if (_googleInitialized) return;
    final clientId =
        (!kIsWeb && Platform.isIOS) ? AppConfig.googleIosClientId : null;
    await GoogleSignIn.instance.initialize(
      clientId: clientId,
      serverClientId: kIsWeb ? null : AppConfig.googleWebClientId,
    );
    _googleInitialized = true;
  }

  /// Launches Google Sign-In UI and returns ID/access tokens, or `null` if cancelled.
  Future<GoogleAuthTokens?> signInWithGoogle() async {
    await _ensureGoogleInitialized();
    try {
      final account = await GoogleSignIn.instance.authenticate(
        scopeHint: const ['email', 'profile'],
      );
      final idToken = account.authentication.idToken;
      String? accessToken;
      if (idToken == null || idToken.isEmpty) {
        final authz = await account.authorizationClient.authorizationForScopes(
          const ['email', 'profile'],
        );
        accessToken = authz?.accessToken;
      }
      if ((idToken == null || idToken.isEmpty) &&
          (accessToken == null || accessToken.isEmpty)) {
        throw Exception('Google did not return an authentication token.');
      }
      return GoogleAuthTokens(idToken: idToken, accessToken: accessToken);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return null;
      }
      rethrow;
    }
  }

  /// Launches Facebook Login UI and returns the OAuth access token, or `null` if cancelled.
  Future<String?> signInWithFacebook() async {
    final result = await FacebookAuth.instance.login(
      permissions: const ['email', 'public_profile'],
      loginTracking: LoginTracking.enabled,
    );
    if (result.status == LoginStatus.cancelled) {
      return null;
    }
    if (result.status != LoginStatus.success || result.accessToken == null) {
      throw Exception(result.message ?? 'Facebook authentication failed.');
    }
    return result.accessToken!.tokenString;
  }

  /// Clears cached third-party SDK sign-in sessions on logout.
  Future<void> signOutAll() async {
    try {
      if (_googleInitialized) {
        await GoogleSignIn.instance.signOut();
      }
    } catch (_) {}
    try {
      await FacebookAuth.instance.logOut();
    } catch (_) {}
  }
}
