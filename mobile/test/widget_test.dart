import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobmatch_app/app/app.dart';
import 'package:jobmatch_app/app/app_page_routes.dart';
import 'package:jobmatch_app/app/app_router.dart';
import 'package:jobmatch_app/core/theme/app_colors.dart';
import 'package:jobmatch_app/core/utils/validators.dart';
import 'package:jobmatch_app/data/models/job_model.dart';
import 'package:jobmatch_app/features/home/widgets/suggested_jobs_deck.dart';
import 'package:jobmatch_app/features/jobs/screens/job_detail_screen.dart';
import 'package:jobmatch_app/features/auth/models/password_recovery_args.dart';
import 'package:jobmatch_app/features/auth/models/password_strength.dart';
import 'package:jobmatch_app/features/auth/providers/auth_provider.dart';
import 'package:jobmatch_app/features/bookmarks/providers/bookmarks_provider.dart';
import 'package:jobmatch_app/features/home/providers/jobs_provider.dart';
import 'package:jobmatch_app/features/matching/providers/matching_provider.dart';
import 'package:jobmatch_app/features/navigation/screens/main_navigation_screen.dart';
import 'package:jobmatch_app/features/auth/screens/forgot_password_screen.dart';
import 'package:jobmatch_app/features/auth/screens/reset_password_screen.dart';
import 'package:jobmatch_app/features/auth/screens/verify_reset_otp_screen.dart';
import 'package:jobmatch_app/features/auth/widgets/otp_pin_input.dart';
import 'package:jobmatch_app/features/auth/widgets/recovery_success_view.dart';
import 'package:jobmatch_app/features/onboarding/screens/onboarding_screen.dart';
import 'package:jobmatch_app/features/profile/screens/profile_setup_screen.dart';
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
    expect(find.text('Enter full name'), findsOneWidget);
    expect(find.text('Phone number (e.g. 012 345 678)'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
    expect(find.text('Sign up with'), findsOneWidget);
    expect(find.bySemanticsLabel('Sign in with Facebook'), findsOneWidget);
    expect(find.bySemanticsLabel('Sign in with Google'), findsOneWidget);
    expect(find.bySemanticsLabel('Sign in with Telegram'), findsOneWidget);

    await tester.ensureVisible(find.text('Log In'));
    await tester.pump(const Duration(milliseconds: 300));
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

  testWidgets(
      'ProfileSetupScreen progresses smoothly across 4 steps and enforces >=1 skill',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: const MaterialApp(
          home: ProfileSetupScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Step 1 of 4: Name + Target Job Title (+ Add custom modal)
    expect(find.text('Step 1 of 4'), findsOneWidget);
    expect(find.text('Candidate'), findsNothing);
    await tester.enterText(
      find.widgetWithText(TextField, 'Full Name (e.g. Dara Sok)'),
      'Dara Sok',
    );
    await tester.ensureVisible(find.text('Add'));
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Add Custom Job Title'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'e.g. Data Analyst, Nurse, Barista'),
      'Data Analyst',
    );
    await tester.pump();
    await tester.tap(find.text('Add').last);
    await tester.pumpAndSettle();
    expect(find.text('Selected: Data Analyst'), findsOneWidget);

    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    // Step 2 of 4: Experience & Education (compact + Add for both sections)
    expect(find.text('Step 2 of 4'), findsOneWidget);
    expect(find.text('Add custom experience'), findsNothing);
    expect(find.text('Add'), findsNWidgets(2));
    await tester.tap(find.text('Junior'));
    await tester.tap(find.text("Bachelor's Degree"));
    await tester.pump();
    expect(find.text('Selected: Junior'), findsOneWidget);

    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    // Step 3 of 4: Location & Expected Monthly Salary Range (+ Add / Custom grid tile)
    expect(find.text('Step 3 of 4'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget);
    expect(find.text('Custom'), findsOneWidget);
    expect(find.text('\$150 - \$250'), findsOneWidget);
    await tester.tap(find.text('Siem Reap'));
    await tester.tap(find.text('\$250 - \$450'));
    await tester.pump();
    expect(find.text('Selected: Siem Reap'), findsOneWidget);
    expect(find.text('Selected: \$250 - \$450'), findsOneWidget);

    // Custom salary range floating modal (From $ -> To $)
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    expect(find.text('From'), findsOneWidget);
    expect(find.text('To (optional)'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '150'), '180');
    await tester.enterText(find.widgetWithText(TextField, '250'), '280');
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.text('Selected: \$180 - \$280'), findsOneWidget);

    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    // Step 4 of 4: Skills selection ('All' first -> 'Popular' -> ...) + Add Skill + UJ-02 check
    expect(find.text('Step 4 of 4'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Popular'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('All')).dx <
          tester.getTopLeft(find.text('Popular')).dx,
      isTrue,
    );
    expect(find.text('Add Skill'), findsOneWidget);
    expect(find.text('Finish & Match Jobs'), findsOneWidget);

    await tester.tap(find.text('Finish & Match Jobs'));
    await tester.pump();
    expect(
      find.text('Please add at least one skill to enable job matching'),
      findsOneWidget,
    );

    await tester.tap(find.text('Flutter'));
    await tester.tap(find.text('Dart'));
    await tester.pump();
    expect(find.text('2 selected'), findsOneWidget);
  });

  testWidgets(
      'ProfileSetupScreen renders all 4 steps cleanly in compact dark mode without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: const ProfileSetupScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Step 1 of 4'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Full Name (e.g. Dara Sok)'),
      'Ricke',
    );
    await tester.tap(find.text('Mobile Developer'));
    await tester.pump();
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    expect(find.text('Step 2 of 4'), findsOneWidget);
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    expect(find.text('Step 3 of 4'), findsOneWidget);
    expect(find.text('\$150 - \$250'), findsOneWidget);
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    expect(find.text('Step 4 of 4'), findsOneWidget);
    expect(find.text('Finish & Match Jobs'), findsOneWidget);
  });

  testWidgets('MainNavigationScreen switches Home <-> Profile without getting stuck',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider(create: (_) => JobsProvider()),
          ChangeNotifierProvider(create: (_) => MatchingProvider()),
          ChangeNotifierProvider(create: (_) => BookmarksProvider()),
        ],
        child: const MaterialApp(home: MainNavigationScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    double currentPage() {
      final pageView = tester.widget<PageView>(
        find.descendant(
          of: find.byType(MainNavigationScreen),
          matching: find.byType(PageView),
        ),
      );
      return pageView.controller?.page ?? -1.0;
    }

    expect(currentPage(), closeTo(0.0, 0.01));

    await tester.tap(find.byIcon(Icons.search_rounded).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(currentPage(), closeTo(1.0, 0.01));

    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(currentPage(), closeTo(4.0, 0.01));

    await tester.tap(find.byIcon(Icons.home_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(currentPage(), closeTo(0.0, 0.01));
  });

  testWidgets(
      'SuggestedJobsDeck swaps cards smoothly on left, right, up, and down drags inside CustomScrollView',
      (WidgetTester tester) async {
    final jobs = [
      (
        job: JobModel(
          id: 1,
          title: 'First Role',
          company: 'Wing',
          location: 'Phnom Penh',
          experienceLevel: 'senior',
          jobType: 'full_time',
          source: 'Telegram',
          sourceUrl: 'https://t.me/test/1',
          skills: const ['Java'],
        ),
        matchScore: 100,
      ),
      (
        job: JobModel(
          id: 2,
          title: 'Second Role',
          company: 'Canadia',
          location: 'Phnom Penh',
          experienceLevel: 'mid',
          jobType: 'full_time',
          source: 'JobNet',
          sourceUrl: 'https://t.me/test/2',
          skills: const ['Flutter'],
        ),
        matchScore: 88,
      ),
      (
        job: JobModel(
          id: 3,
          title: 'Third Role',
          company: 'PRASAC',
          location: 'Siem Reap',
          experienceLevel: 'junior',
          jobType: 'full_time',
          source: 'BongThom',
          sourceUrl: 'https://t.me/test/3',
          skills: const ['Python'],
        ),
        matchScore: 76,
      ),
    ];

    JobModel? viewedJob;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: SuggestedJobsDeck(
                  items: jobs,
                  isBookmarked: (_) => false,
                  onViewJob: (j) => viewedJob = j,
                  onBookmarkToggle: (_) {},
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // Clean deck without bottom dots / "5 / 20" counter pill; front card = id 1.
    expect(find.textContaining(' / '), findsNothing);
    await tester.tap(find.text('View Job').last);
    expect(viewedJob?.id, 1);

    // Auto-rotation top-to-down (3000ms + 760ms): advances 1 -> 2 -> 3 -> wraps to 1.
    await tester.pump(const Duration(milliseconds: 3000));
    await tester.pump(const Duration(milliseconds: 820));
    await tester.tap(find.text('View Job').last);
    expect(viewedJob?.id, 2);

    await tester.pump(const Duration(milliseconds: 3000));
    await tester.pump(const Duration(milliseconds: 820));
    await tester.tap(find.text('View Job').last);
    expect(viewedJob?.id, 3);

    await tester.pump(const Duration(milliseconds: 3000));
    await tester.pump(const Duration(milliseconds: 820));
    await tester.tap(find.text('View Job').last);
    expect(viewedJob?.id, 1);

    // Drag DOWN -> rotates top-to-down 1 -> 2.
    await tester.drag(find.byType(SuggestedJobsDeck), const Offset(0, 140));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View Job').last);
    expect(viewedJob?.id, 2);

    // Drag UP -> reverses back 2 -> 1.
    await tester.drag(find.byType(SuggestedJobsDeck), const Offset(0, -140));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View Job').last);
    expect(viewedJob?.id, 1);

    // Curved/diagonal LEFT swipe -> must advance smoothly 1 -> 2.
    final center = tester.getCenter(find.byType(SuggestedJobsDeck));
    final curvedLeft = await tester.startGesture(center);
    await curvedLeft.moveBy(const Offset(-20, -25));
    await tester.pump();
    await curvedLeft.moveBy(const Offset(-140, 15));
    await tester.pump();
    await curvedLeft.up();
    await tester.pumpAndSettle();
    await tester.tap(find.text('View Job').last);
    expect(viewedJob?.id, 2);

    // Curved/diagonal RIGHT swipe -> advances smoothly 2 -> 3.
    await tester.drag(find.byType(SuggestedJobsDeck), const Offset(160, -20));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View Job').last);
    expect(viewedJob?.id, 3);

    // Top-to-down auto-rotation MUST resume automatically after left/right swipes (3 -> 1).
    await tester.pump(const Duration(milliseconds: 3000));
    await tester.pump(const Duration(milliseconds: 820));
    await tester.tap(find.text('View Job').last);
    expect(viewedJob?.id, 1);
  });

  testWidgets('JobDetailScreen renders floating Apply Now CTA and formatted metadata cleanly',
      (WidgetTester tester) async {
    final job = JobModel(
      id: 42,
      title: 'Senior UI/UX Designer',
      company: 'Wing Bank',
      location: 'Phnom Penh',
      experienceLevel: 'mid',
      jobType: 'full_time',
      workArrangement: 'hybrid',
      jobCategory: 'Design',
      source: 'Telegram',
      sourceUrl: 'https://t.me/test/42',
      skills: const ['Figma', 'UI/UX'],
      description: 'Create user flows, wireframes, and high-fidelity prototypes.',
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => JobsProvider()),
          ChangeNotifierProvider(create: (_) => BookmarksProvider()),
        ],
        child: MaterialApp(home: JobDetailScreen(job: job)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Apply Now'), findsOneWidget);
    expect(find.text('Senior UI/UX Designer'), findsOneWidget);
    expect(find.text('Full-Time'), findsOneWidget);
    expect(find.text('Mid-Level'), findsOneWidget);
    expect(find.text('Hybrid'), findsOneWidget);
    expect(find.text('Negotiable'), findsOneWidget);
    expect(
      find.text('Create user flows, wireframes, and high-fidelity prototypes.'),
      findsOneWidget,
    );

    await tester.tap(find.byIcon(Icons.favorite_border_rounded));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
  });
}
