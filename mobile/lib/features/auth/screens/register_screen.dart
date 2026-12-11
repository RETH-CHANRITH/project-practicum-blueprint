import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/validators.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_card_scaffold.dart';
import '../widgets/auth_gradient_button.dart';
import '../widgets/auth_pill_field.dart';
import '../widgets/password_strength_meter.dart';
import '../widgets/social_auth_section.dart';

/// SCR-02: Candidate Registration Screen.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  String _passwordInput = '';
  String _confirmPasswordInput = '';

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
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

    final authProvider = context.read<AuthProvider>();
    final success = await authProvider.register(
      _emailController.text.trim(),
      _passwordController.text,
      fullName: _nameController.text.trim(),
      phoneNumber: _phoneController.text.trim(),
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
    final passwordsMatch = _passwordInput.length >= 8 &&
        _confirmPasswordInput.isNotEmpty &&
        _confirmPasswordInput == _passwordInput;

    return AuthCardScaffold(
      eyebrow: 'NEW CANDIDATE',
      title: 'Create Your Account',
      subtitle:
          "We're here to help you reach the next\nstep in your career. Are you ready?",
      onBack: _handleBack,
      switchPrompt: 'Already have an account?',
      switchActionLabel: 'Log In',
      onSwitchAction: () => Navigator.pushReplacementNamed(
        context,
        AppRouter.login,
      ),
      socialSection: SocialAuthSection(
        label: 'Sign up with',
        onAuthenticated: _navigateAfterAuth,
      ),
      formContent: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthPillField(
              controller: _nameController,
              hintText: 'Enter full name',
              prefixIcon: Icons.person_outline_rounded,
              keyboardType: TextInputType.name,
              validator: (val) {
                final trimmed = (val ?? '').trim();
                if (trimmed.length < 2) {
                  return 'Please enter your full name';
                }
                return null;
              },
            ),
            const SizedBox(height: 10),
            AuthPillField(
              controller: _emailController,
              hintText: 'Enter email',
              prefixIcon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              validator: Validators.validateEmail,
            ),
            const SizedBox(height: 10),
            AuthPillField(
              controller: _phoneController,
              hintText: 'Phone number (e.g. 012 345 678)',
              prefixIcon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
              validator: Validators.validatePhone,
            ),
            const SizedBox(height: 10),
            AuthPillField(
              controller: _passwordController,
              hintText: 'Enter password (min 8 chars)',
              prefixIcon: Icons.lock_outline_rounded,
              obscureText: _obscurePassword,
              onChanged: (value) => setState(() => _passwordInput = value),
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
            PasswordStrengthMeter(password: _passwordInput),
            const SizedBox(height: 10),
            AuthPillField(
              controller: _confirmPasswordController,
              hintText: 'Confirm password',
              prefixIcon: passwordsMatch
                  ? Icons.verified_rounded
                  : Icons.verified_outlined,
              prefixIconColor: passwordsMatch ? AppColors.primary : null,
              obscureText: _obscureConfirm,
              textInputAction: TextInputAction.done,
              onChanged: (value) =>
                  setState(() => _confirmPasswordInput = value),
              onFieldSubmitted: (_) => _submit(),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureConfirm
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppColors.textMuted,
                  size: 20,
                ),
                onPressed: () =>
                    setState(() => _obscureConfirm = !_obscureConfirm),
              ),
              validator: (val) => Validators.validateConfirmPassword(
                val,
                _passwordController.text,
              ),
            ),
            const SizedBox(height: 18),
            AuthGradientButton(
              text: 'Get Started',
              isLoading: auth.isLoading,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
