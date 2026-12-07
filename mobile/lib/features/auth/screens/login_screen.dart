import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/validators.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_card_scaffold.dart';
import '../widgets/auth_gradient_button.dart';
import '../widgets/auth_pill_field.dart';
import '../widgets/social_auth_section.dart';

/// SCR-02: Candidate Login Screen.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocusNode = FocusNode();
  bool _obscurePassword = true;
  bool _rememberMe = true;
  bool _showRecoveredHint = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyRecoveredIdentifier(
        context.read<AuthProvider>().consumeRecoveredIdentifier(),
      );
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  void _applyRecoveredIdentifier(String? recovered) {
    if (recovered == null || recovered.isEmpty) return;
    _emailController.text = recovered;
    _passwordController.clear();
    setState(() => _showRecoveredHint = true);
    Future.delayed(const Duration(milliseconds: 320), () {
      if (mounted) _passwordFocusNode.requestFocus();
    });
  }

  void _handleBack() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacementNamed(context, AppRouter.authWelcome);
    }
  }

  void _navigateAfterAuth() {
    final needsSetup = context.read<AuthProvider>().needsProfileSetup;
    Navigator.pushNamedAndRemoveUntil(
      context,
      needsSetup ? AppRouter.profileSetup : AppRouter.mainNav,
      (route) => false,
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    if (_showRecoveredHint) {
      setState(() => _showRecoveredHint = false);
    }

    final authProvider = context.read<AuthProvider>();
    final success = await authProvider.login(
      _emailController.text.trim(),
      _passwordController.text,
    );

    if (!mounted) return;
    if (success) {
      _navigateAfterAuth();
    } else if (authProvider.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(authProvider.errorMessage!),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return AuthCardScaffold(
      eyebrow: 'SIGN IN',
      title: 'Welcome Back',
      subtitle:
          'Ready to continue your career journey?\nYour next role is right here.',
      onBack: _handleBack,
      switchPrompt: "Don't have an account?",
      switchActionLabel: 'Sign Up',
      onSwitchAction: () =>
          Navigator.pushReplacementNamed(context, AppRouter.register),
      socialSection: SocialAuthSection(
        label: 'Sign in with',
        onAuthenticated: _navigateAfterAuth,
      ),
      formContent: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: _showRecoveredHint
                    ? Container(
                        key: const ValueKey('recovered_hint'),
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.secondaryLight.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.secondary.withValues(alpha: 0.32),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.verified_rounded,
                              size: 17,
                              color: AppColors.secondaryDark,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'Password updated — enter your new password to sign in.',
                                style: AppTextStyles.caption.copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.secondaryDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(key: ValueKey('no_recovered_hint')),
              ),
            ),
            AuthPillField(
              controller: _emailController,
              hintText: 'Email or phone number',
              prefixIcon: Icons.person_outline_rounded,
              prefixIconColor: _showRecoveredHint ? AppColors.primary : null,
              keyboardType: TextInputType.emailAddress,
              onChanged: (_) {
                if (_showRecoveredHint) {
                  setState(() => _showRecoveredHint = false);
                }
              },
              validator: Validators.validateEmailOrPhone,
            ),
            const SizedBox(height: 16),
            AuthPillField(
              controller: _passwordController,
              focusNode: _passwordFocusNode,
              hintText: 'Password',
              prefixIcon: Icons.lock_outline_rounded,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppColors.textMuted,
                  size: 20,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
              validator: Validators.validatePassword,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _rememberMe = !_rememberMe),
                    behavior: HitTestBehavior.opaque,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 22,
                          height: 22,
                          child: Checkbox(
                            value: _rememberMe,
                            onChanged: (v) =>
                                setState(() => _rememberMe = v ?? _rememberMe),
                            activeColor: AppColors.primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(5),
                            ),
                            side: const BorderSide(
                              color: AppColors.primary,
                              width: 1.4,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Remember me',
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodySmall.copyWith(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () async {
                    final prefill = _emailController.text.trim();
                    final result = await Navigator.pushNamed(
                      context,
                      AppRouter.forgotPassword,
                      arguments: prefill.isNotEmpty ? prefill : null,
                    );
                    if (!context.mounted) return;
                    final recovered = context
                            .read<AuthProvider>()
                            .consumeRecoveredIdentifier() ??
                        (result is String ? result : null);
                    _applyRecoveredIdentifier(recovered);
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'Forgot Password?',
                    style: AppTextStyles.bodySmall.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 26),
            AuthGradientButton(
              text: 'Log In',
              isLoading: auth.isLoading,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
