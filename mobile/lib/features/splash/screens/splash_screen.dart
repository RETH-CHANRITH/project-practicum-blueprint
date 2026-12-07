import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/app_router.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../auth/providers/auth_provider.dart';
import '../widgets/cosmic_backdrop.dart';
import '../widgets/earth_to_cambodia_hero.dart';
import '../widgets/splash_brand_title.dart';
import '../widgets/splash_expression_loader.dart';

/// Pure Splash Screen orchestrating the cosmic Earth-to-Cambodia zoom reveal
/// and nationwide job location pins while verifying the persisted JWT session.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late final AnimationController _pulseController;
  Timer? _minDelayTimer;
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4350),
    )..forward();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    // Defer session check until after the first frame so AuthProvider
    // does not call notifyListeners() synchronously during widget build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _initialize();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_precached) return;
    _precached = true;

    precacheImage(
      ResizeImage(const AssetImage('assets/images/splash_earth.png'), width: 640),
      context,
    );
    for (final path in const [
      'assets/images/onboarding_jobs.png',
      'assets/images/onboarding_matching.png',
      'assets/images/onboarding_apply.png',
      'assets/images/auth_welcome.png',
    ]) {
      precacheImage(AssetImage(path), context);
    }
    unawaited(AppTextStyles.warmUp());
  }

  @override
  void dispose() {
    _minDelayTimer?.cancel();
    _pulseController.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    final authProvider = context.read<AuthProvider>();
    final delayCompleter = Completer<void>();
    _minDelayTimer = Timer(const Duration(milliseconds: 4550), () {
      if (!delayCompleter.isCompleted) delayCompleter.complete();
    });

    final results = await Future.wait<dynamic>([
      authProvider.checkSession(),
      delayCompleter.future,
    ]);
    if (!mounted) return;

    final hasSession = results.first as bool;
    Navigator.pushReplacementNamed(
      context,
      hasSession ? AppRouter.mainNav : AppRouter.onboarding,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          CosmicBackdrop(progress: _controller),
          SafeArea(
            child: Column(
              children: [
                const Spacer(flex: 5),
                EarthToCambodiaHero(
                  progress: _controller,
                  pulseProgress: _pulseController,
                  size: 296,
                ),
                const SizedBox(height: 12),
                SplashBrandTitle(progress: _controller),
                const Spacer(flex: 3),
                SplashExpressionLoader(
                  progress: _controller,
                  pulseProgress: _pulseController,
                  size: 62,
                ),
                const Spacer(flex: 2),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
