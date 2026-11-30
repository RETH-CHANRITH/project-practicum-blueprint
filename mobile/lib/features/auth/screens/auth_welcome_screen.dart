import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../app/app_router.dart';
import '../../../core/theme/app_text_styles.dart';
import '../widgets/auth_wave_header.dart';

/// Auth Entry Screen: full-bleed JobMatch blue-to-mint flowing concentric-wave
/// backdrop, staggered entrance, floating editorial character spotlight,
/// white "Create Account" pill, and outlined "Log In" pill.
class AuthWelcomeScreen extends StatefulWidget {
  const AuthWelcomeScreen({super.key});

  @override
  State<AuthWelcomeScreen> createState() => _AuthWelcomeScreenState();
}

class _AuthWelcomeScreenState extends State<AuthWelcomeScreen>
    with TickerProviderStateMixin {
  late final AnimationController _floatController;
  late final AnimationController _enterController;
  late final AnimationController _welcomeLoopController;

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat(reverse: true);

    _enterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    )..forward();

    // Continuously loops the "W -> e -> l -> c -> o -> m -> e" letter reveal
    // forever, including after popping back from Login or Register.
    _welcomeLoopController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    precacheImage(const AssetImage('assets/images/auth_welcome.png'), context);
  }

  @override
  void dispose() {
    _welcomeLoopController.dispose();
    _enterController.dispose();
    _floatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final subtitleFade = CurvedAnimation(
      parent: _enterController,
      curve: const Interval(0.36, 0.74, curve: Curves.easeOutCubic),
    );
    final heroFade = CurvedAnimation(
      parent: _enterController,
      curve: const Interval(0.20, 0.78, curve: Curves.easeOutCubic),
    );
    final actionsFade = CurvedAnimation(
      parent: _enterController,
      curve: const Interval(0.40, 1.0, curve: Curves.easeOutCubic),
    );

    const welcomeWord = 'Welcome';
    final titleBaseStyle = AppTextStyles.h1.copyWith(
      fontSize: 33,
      fontWeight: FontWeight.w700,
      color: Colors.white,
      letterSpacing: -0.6,
    );

    return Scaffold(
      body: SizedBox.expand(
        child: AuthGradientBackdrop(
          waveOriginFactor: const Offset(0.55, 0.28),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Spacer(flex: 2),
                  AnimatedBuilder(
                    animation: _welcomeLoopController,
                    builder: (context, _) {
                      final cycle = _welcomeLoopController.value;
                      // 0.00 -> 0.42: reveal W..e one by one (~1.09s)
                      // 0.42 -> 0.86: hold clearly visible
                      // 0.86 -> 1.00: soft fade out before next loop
                      final revealT = (cycle / 0.42).clamp(0.0, 1.0);
                      final exitFade = cycle <= 0.86
                          ? 1.0
                          : (1.0 - (cycle - 0.86) / 0.14).clamp(0.0, 1.0);

                      const charWindow = 0.24;
                      final count = welcomeWord.length;

                      return Text.rich(
                        TextSpan(
                          children: List.generate(count, (i) {
                            final charStart =
                                (i / count) * (1.0 - charWindow);
                            final localAlpha =
                                ((revealT - charStart) / charWindow)
                                    .clamp(0.0, 1.0) *
                                exitFade;
                            return TextSpan(
                              text: welcomeWord[i],
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: localAlpha),
                              ),
                            );
                          }),
                        ),
                        textAlign: TextAlign.center,
                        style: titleBaseStyle,
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  FadeTransition(
                    opacity: subtitleFade,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.08),
                        end: Offset.zero,
                      ).animate(subtitleFade),
                      child: Text(
                        'Hi there!\nWe are here to help you find your ideal match.\nThe choice is yours: Log in or create an account.',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.body.copyWith(
                          fontSize: 13.5,
                          height: 1.5,
                          color: Colors.white.withValues(alpha: 0.90),
                        ),
                      ),
                    ),
                  ),
                  const Spacer(flex: 2),
                  FadeTransition(
                    opacity: heroFade,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.92, end: 1.0)
                          .animate(heroFade),
                      child: Center(
                        child: AnimatedBuilder(
                          animation: _floatController,
                          builder: (context, child) {
                            final dy = Curves.easeInOut
                                    .transform(_floatController.value) *
                                -8.0;
                            return Transform.translate(
                              offset: Offset(0, dy),
                              child: child,
                            );
                          },
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: 224,
                                height: 224,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      Colors.white.withValues(alpha: 0.24),
                                      Colors.white.withValues(alpha: 0.0),
                                    ],
                                  ),
                                ),
                              ),
                              Image.asset(
                                'assets/images/auth_welcome.png',
                                height: 252,
                                fit: BoxFit.contain,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Spacer(flex: 2),
                  FadeTransition(
                    opacity: actionsFade,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.14),
                        end: Offset.zero,
                      ).animate(actionsFade),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _WelcomePrimaryPill(
                            label: 'Create Account',
                            onPressed: () => Navigator.pushNamed(
                              context,
                              AppRouter.register,
                            ),
                          ),
                          const SizedBox(height: 14),
                          _WelcomeOutlinePill(
                            label: 'Log In',
                            onPressed: () => Navigator.pushNamed(
                              context,
                              AppRouter.login,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WelcomePrimaryPill extends StatefulWidget {
  final String label;
  final VoidCallback onPressed;

  const _WelcomePrimaryPill({
    required this.label,
    required this.onPressed,
  });

  @override
  State<_WelcomePrimaryPill> createState() => _WelcomePrimaryPillState();
}

class _WelcomePrimaryPillState extends State<_WelcomePrimaryPill> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _pressed ? 0.97 : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF041D3D).withValues(alpha: 0.18),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              widget.onPressed();
            },
            onHighlightChanged: (v) {
              if (_pressed != v) setState(() => _pressed = v);
            },
            child: Center(
              child: Text(
                widget.label,
                style: AppTextStyles.button.copyWith(
                  color: const Color(0xFF0F172A),
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WelcomeOutlinePill extends StatefulWidget {
  final String label;
  final VoidCallback onPressed;

  const _WelcomeOutlinePill({
    required this.label,
    required this.onPressed,
  });

  @override
  State<_WelcomeOutlinePill> createState() => _WelcomeOutlinePillState();
}

class _WelcomeOutlinePillState extends State<_WelcomeOutlinePill> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _pressed ? 0.97 : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.85),
            width: 1.4,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              widget.onPressed();
            },
            onHighlightChanged: (v) {
              if (_pressed != v) setState(() => _pressed = v);
            },
            child: Center(
              child: Text(
                widget.label,
                style: AppTextStyles.button.copyWith(
                  color: Colors.white,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
