import 'package:flutter/material.dart';
import '../data/models/job_model.dart';
import '../features/auth/models/password_recovery_args.dart';
import '../features/auth/screens/auth_welcome_screen.dart';
import '../features/auth/screens/forgot_password_screen.dart';
import '../features/auth/screens/login_screen.dart';
import '../features/auth/screens/register_screen.dart';
import '../features/auth/screens/reset_password_screen.dart';
import '../features/auth/screens/verify_reset_otp_screen.dart';
import '../features/companies/screens/company_profile_screen.dart';
import '../features/jobs/screens/all_jobs_screen.dart';
import '../features/jobs/screens/job_detail_screen.dart';
import '../features/navigation/screens/main_navigation_screen.dart';
import '../features/notifications/screens/notifications_screen.dart';
import '../features/onboarding/screens/onboarding_screen.dart';
import '../features/profile/screens/profile_setup_screen.dart';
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
  static const String profileSetup = '/profile-setup';
  static const String mainNav = '/main';
  static const String jobDetail = '/job-detail';
  static const String allJobs = '/all-jobs';
  static const String companyProfile = '/company-profile';
  static const String notifications = '/notifications';

  static Route<dynamic> generateRoute(RouteSettings settings) {
    switch (settings.name) {
      case splash:
        return AppPageRoutes.slideRightToLeft(
          page: const SplashScreen(),
          settings: settings,
        );
      case onboarding:
        return AppPageRoutes.fadeScale(
          page: const OnboardingScreen(),
          settings: settings,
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
      case profileSetup:
        return AppPageRoutes.slideRightToLeft(
          page: const ProfileSetupScreen(),
          settings: settings,
        );
      case mainNav:
        final initialIndex = settings.arguments as int? ?? 0;
        return AppPageRoutes.slideRightToLeft(
          page: MainNavigationScreen(initialIndex: initialIndex),
          settings: settings,
        );
      case jobDetail:
        final rawArgs = settings.arguments;
        final job = rawArgs is JobDetailArgs ? rawArgs.job : rawArgs as JobModel;
        final missingSkills =
            rawArgs is JobDetailArgs ? rawArgs.missingSkills : const <String>[];
        return AppPageRoutes.slideRightToLeft(
          page: JobDetailScreen(job: job, missingSkills: missingSkills),
          settings: settings,
        );
      case allJobs:
        return AppPageRoutes.slideRightToLeft(
          page: const AllJobsScreen(),
          settings: settings,
        );
      case companyProfile:
        final args = settings.arguments as CompanyProfileArgs;
        return AppPageRoutes.slideRightToLeft(
          page: CompanyProfileScreen(args: args),
          settings: settings,
        );
      case notifications:
        return AppPageRoutes.slideRightToLeft(
          page: const NotificationsScreen(),
          settings: settings,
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
