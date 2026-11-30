import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobmatch_app/app/app.dart';
import 'package:jobmatch_app/app/app_page_routes.dart';
import 'package:jobmatch_app/app/app_router.dart';
import 'package:jobmatch_app/core/theme/app_colors.dart';
import 'package:jobmatch_app/core/utils/validators.dart';
import 'package:jobmatch_app/features/auth/models/password_recovery_args.dart';
import 'package:jobmatch_app/features/auth/models/password_strength.dart';
import 'package:jobmatch_app/features/auth/providers/auth_provider.dart';
import 'package:jobmatch_app/features/auth/screens/forgot_password_screen.dart';
import 'package:jobmatch_app/features/auth/screens/reset_password_screen.dart';
import 'package:jobmatch_app/features/auth/screens/verify_reset_otp_screen.dart';
import 'package:jobmatch_app/features/auth/widgets/otp_pin_input.dart';
import 'package:jobmatch_app/features/auth/widgets/recovery_success_view.dart';
import 'package:jobmatch_app/features/onboarding/screens/onboarding_screen.dart';
import 'package:jobmatch_app/features/splash/widgets/cosmic_backdrop.dart';
import 'package:jobmatch_app/features/splash/widgets/earth_to_cambodia_hero.dart';
import 'package:jobmatch_app/features/splash/widgets/splash_expression_loader.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('JobMatchApp splash renders Earth-to-Cambodia hero then waits cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(const JobMatchApp());
    expect(find.byType(JobMatchApp), findsOneWidget);
    expect(find.byType(CosmicBackdrop), findsOneWidget);
    expect(find.byType(EarthToCambodiaHero), findsOneWidget);
    expect(find.byType(SplashExpressionLoader), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 4150));
    expect(find.text('AI-Assisted Job Aggregation & Matching'), findsOneWidget);
    expect(find.text('All Provinces • Live Opportunities'), findsNothing);

    // Wait cleanly past the 4.55s splash timer so no delayed timer stays open.
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('AppPageRoutes slideRightToLeft transitions forward and back cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                AppPageRoutes.slideRightToLeft(
                  page: const Scaffold(body: Text('NextScreen')),
                  settings: const RouteSettings(name: '/next'),
                ),
              ),
              child: const Text('GoNext'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('GoNext'));
    await tester.pumpAndSettle();
    expect(find.text('NextScreen'), findsOneWidget);

    Navigator.of(tester.element(find.text('NextScreen'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('GoNext'), findsOneWidget);
  });

  testWidgets(
      'OnboardingScreen shows Get Started -> Next -> Next then routes to LoginScreen',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: MaterialApp(
          home: const OnboardingScreen(),
          onGenerateRoute: AppRouter.generateRoute,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // Slide 1: Skip + Get Started (no arrow icon button).
    expect(find.text('Skip'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);
    expect(find.text('Get Started'), findsOneWidget);
    expect(find.text('Browse All Cambodia Jobs'), findsOneWidget);

    // Tap Get Started -> Slide 2 (Next).
    await tester.tap(find.text('Get Started'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    expect(find.text('Match Your Skills with AI'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);
    expect(find.text('Next'), findsOneWidget);

    // Tap Next -> Slide 3 (Next).
    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    expect(find.text('Save & Apply on Time'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);
    expect(find.text('Next'), findsOneWidget);

    // Tap Next on final slide -> navigates to AuthWelcomeScreen.
    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.text('Welcome'), findsOneWidget);
    expect(find.text('Create Account'), findsOneWidget);
    expect(find.text('Log In'), findsOneWidget);

    // Tap Create Account -> RegisterScreen, then Log In -> LoginScreen.
    await tester.tap(find.text('Create Account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.text('Create Your Account'), findsOneWidget);
    expect(find.text('Phone number (e.g. 012 345 678)'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
    expect(find.text('Sign up with'), findsOneWidget);
    expect(find.bySemanticsLabel('Sign in with Facebook'), findsOneWidget);
    expect(find.bySemanticsLabel('Sign in with Google'), findsOneWidget);
    expect(find.bySemanticsLabel('Sign in with Telegram'), findsOneWidget);

    await tester.tap(find.text('Log In'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('Email or phone number'), findsOneWidget);
    expect(find.text('Sign in with'), findsOneWidget);
    expect(find.bySemanticsLabel('Sign in with Facebook'), findsOneWidget);
    expect(find.bySemanticsLabel('Sign in with Google'), findsOneWidget);
    expect(find.bySemanticsLabel('Sign in with Telegram'), findsOneWidget);

    // Tap Back -> returns cleanly to AuthWelcomeScreen.
    await tester.tap(find.text('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.text('Welcome'), findsOneWidget);

    // Tap Log In -> LoginScreen, then Sign Up -> RegisterScreen.
    await tester.tap(find.text('Log In'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email or phone number'),
      'dara@example.com',
    );
    await tester.tap(find.text('Forgot Password?'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.text('Send Reset Code'), findsOneWidget);
    expect(find.text('dara@example.com'), findsOneWidget);

    await tester.tap(find.text('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.text('Welcome Back'), findsOneWidget);

    await tester.tap(find.text('Sign Up'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.text('Create Your Account'), findsOneWidget);

    // Live password strength indicator reacts from Weak -> Strong.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Enter password (min 8 chars)'),
      'abc',
    );
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.text('Weak'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Enter password (min 8 chars)'),
      'JobMatch99!',
    );
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.text('Strong'), findsOneWidget);
  });

  test('Validators and PasswordStrength evaluate auth inputs accurately', () {
    expect(Validators.validatePhone('012 345 678'), isNull);
    expect(Validators.validatePhone('+855 12 345 678'), isNull);
    expect(Validators.validatePhone('123'), isNotNull);
    expect(Validators.validateEmailOrPhone('dara@example.com'), isNull);
    expect(Validators.validateEmailOrPhone('012 345 678'), isNull);
    expect(Validators.validateEmailOrPhone(''), isNotNull);
    expect(Validators.validateOtpCode('123456'), isNull);
    expect(Validators.validateOtpCode('12345'), isNotNull);
    expect(Validators.validateOtpCode(''), isNotNull);

    expect(
      PasswordStrength.evaluate('').level,
      PasswordStrengthLevel.empty,
    );
    expect(
      PasswordStrength.evaluate('Ab1!').level,
      PasswordStrengthLevel.weak,
    );
    expect(
      PasswordStrength.evaluate('abcdefgh').level,
      PasswordStrengthLevel.weak,
    );
    expect(
      PasswordStrength.evaluate('Abcdefgh').level,
      PasswordStrengthLevel.fair,
    );
    expect(
      PasswordStrength.evaluate('Abcdefg1').level,
      PasswordStrengthLevel.good,
    );
    expect(
      PasswordStrength.evaluate('Abcdefg1!').level,
      PasswordStrengthLevel.strong,
    );
  });

  testWidgets(
      'Password recovery renders 3 separate screens cleanly without stepper bar',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // 1. ForgotPasswordScreen (Account lookup only + dynamic Email/Phone badge)
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: const MaterialApp(
          home: ForgotPasswordScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.text('Send Reset Code'), findsOneWidget);
    expect(find.text('Account'), findsNothing);
    expect(find.text('Verify & Reset'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email or phone number'),
      '012 345 678',
    );
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.text('Phone'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email or phone number'),
      'dara@gmail.com',
    );
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.text('Email'), findsOneWidget);

    // 2. VerifyResetOtpScreen (Dedicated OTP screen only — no password fields)
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: const MaterialApp(
          home: VerifyResetOtpScreen(
            args: PasswordResetOtpArgs(
              identifier: 'dara@gmail.com',
              maskedEmail: 'd***a@gmail.com',
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Enter Reset Code'), findsOneWidget);
    expect(find.text('Verify Code'), findsOneWidget);
    expect(find.byType(OtpPinInput), findsOneWidget);
    expect(find.text('New password (min 8 chars)'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('otp_hidden_input')),
      '482910',
    );
    await tester.pump();

    // 3. ResetPasswordScreen (Dedicated New Password screen only — no OTP field)
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: const MaterialApp(
          home: ResetPasswordScreen(
            args: ResetPasswordArgs(
              identifier: 'dara@gmail.com',
              maskedEmail: 'd***a@gmail.com',
              code: '482910',
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Create New Password'), findsOneWidget);
    expect(find.text('New password (min 8 chars)'), findsOneWidget);
    expect(find.text('Confirm new password'), findsOneWidget);
    expect(find.text('Reset Password'), findsOneWidget);
    expect(find.byType(OtpPinInput), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'New password (min 8 chars)'),
      'Chanrith1280@',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm new password'),
      'wrong',
    );
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.byIcon(Icons.verified_outlined), findsOneWidget);
    expect(find.byIcon(Icons.verified_rounded), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm new password'),
      'Chanrith1280@',
    );
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.byIcon(Icons.verified_rounded), findsOneWidget);
    final matchIcon = tester.widget<Icon>(find.byIcon(Icons.verified_rounded));
    expect(matchIcon.color, AppColors.primary);

    // 4. RecoverySuccessView elevated card & callback check
    var returnedToLogin = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RecoverySuccessView(
              accountLabel: 'paul168hola@gmail.com',
              onReturnToLogin: () => returnedToLogin = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ACCOUNT SECURED'), findsOneWidget);
    expect(find.text('paul168hola@gmail.com'), findsOneWidget);
    await tester.tap(find.text('Back to Log In'));
    await tester.pump();
    expect(returnedToLogin, isTrue);

    // 5. AuthProvider recovered identifier pre-fill helper consumes once
    final authProvider = AuthProvider();
    authProvider.setRecoveredIdentifier('paul168hola@gmail.com');
    expect(authProvider.consumeRecoveredIdentifier(), 'paul168hola@gmail.com');
    expect(authProvider.consumeRecoveredIdentifier(), isNull);
  });
}
