import 'package:flutter/material.dart';
import '../data/models/job_model.dart';
import '../features/auth/models/password_recovery_args.dart';
import '../features/auth/screens/auth_welcome_screen.dart';
import '../features/auth/screens/forgot_password_screen.dart';
import '../features/auth/screens/login_screen.dart';
import '../features/auth/screens/register_screen.dart';
import '../features/auth/screens/reset_password_screen.dart';
import '../features/auth/screens/verify_reset_otp_screen.dart';
import '../features/jobs/screens/job_detail_screen.dart';
import '../features/navigation/screens/main_navigation_screen.dart';
import '../features/onboarding/screens/onboarding_screen.dart';
import '../features/splash/screens/splash_screen.dart';
import 'app_page_routes.dart';

/// Centralized application route definitions and custom smooth route transitions.
class AppRouter {
  static const String splash = '/';
  static const String onboarding = '/onboarding';
  static const String authWelcome = '/welcome';
  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';
  static const String verifyResetOtp = '/verify-reset-otp';
  static const String resetPassword = '/reset-password';
  static const String mainNav = '/main';
  static const String jobDetail = '/job-detail';

  static Route<dynamic> generateRoute(RouteSettings settings) {
    switch (settings.name) {
      case splash:
        return AppPageRoutes.slideRightToLeft(
          page: const SplashScreen(),
          settings: settings,
        );
      case onboarding:
        return AppPageRoutes.slideRightToLeft(
          page: const OnboardingScreen(),
          settings: settings,
          duration: const Duration(milliseconds: 700),
        );
      case authWelcome:
        return AppPageRoutes.slideRightToLeft(
          page: const AuthWelcomeScreen(),
          settings: settings,
        );
      case login:
        return AppPageRoutes.slideRightToLeft(
          page: const LoginScreen(),
          settings: settings,
        );
      case register:
        return AppPageRoutes.slideRightToLeft(
          page: const RegisterScreen(),
          settings: settings,
        );
      case forgotPassword:
        final initialIdentifier = settings.arguments as String?;
        return AppPageRoutes.slideRightToLeft(
          page: ForgotPasswordScreen(initialIdentifier: initialIdentifier),
          settings: settings,
        );
      case verifyResetOtp:
        final args = settings.arguments as PasswordResetOtpArgs;
        return AppPageRoutes.slideRightToLeft(
          page: VerifyResetOtpScreen(args: args),
          settings: settings,
        );
      case resetPassword:
        final args = settings.arguments as ResetPasswordArgs;
        return AppPageRoutes.slideRightToLeft(
          page: ResetPasswordScreen(args: args),
          settings: settings,
        );
      case mainNav:
        final initialIndex = settings.arguments as int? ?? 0;
        return AppPageRoutes.slideRightToLeft(
          page: MainNavigationScreen(initialIndex: initialIndex),
          settings: settings,
        );
      case jobDetail:
        final job = settings.arguments as JobModel;
        return AppPageRoutes.slideRightToLeft(
          page: JobDetailScreen(job: job),
          settings: settings,
          duration: const Duration(milliseconds: 500),
        );
      default:
        return AppPageRoutes.slideRightToLeft(
          page: const Scaffold(
            body: Center(child: Text('Route not found')),
          ),
          settings: settings,
        );
    }
  }
}
