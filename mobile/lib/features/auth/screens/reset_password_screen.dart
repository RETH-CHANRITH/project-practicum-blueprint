import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/validators.dart';
import '../models/password_recovery_args.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_card_scaffold.dart';
import '../widgets/auth_gradient_button.dart';
import '../widgets/auth_pill_field.dart';
import '../widgets/password_strength_meter.dart';
import '../widgets/recovery_feedback.dart';
import '../widgets/recovery_success_view.dart';

/// SCR-02C: Step 3 of Password Recovery — Dedicated Create New Password screen.
class ResetPasswordScreen extends StatefulWidget {
  final ResetPasswordArgs args;

  const ResetPasswordScreen({super.key, required this.args});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  String _passwordInput = '';
  String _confirmPasswordInput = '';
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _resetComplete = false;

  @override
  void dispose() {
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _handleBack() {
    if (_resetComplete) {
      _returnToLogin();
      return;
    }
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacementNamed(context, AppRouter.login);
    }
  }

  void _returnToLogin() {
    final navigator = Navigator.of(context);
    var foundLogin = false;
    navigator.popUntil((route) {
      if (route.settings.name == AppRouter.login) {
        foundLogin = true;
        return true;
      }
      return route.isFirst;
    });
    if (!foundLogin) {
      navigator.pushReplacementNamed(AppRouter.login);
    }
  }

  Future<void> _submitReset() async {
    if (!_formKey.currentState!.validate()) return;

    final authProvider = context.read<AuthProvider>();
    final message = await authProvider.resetPassword(
      identifier: widget.args.identifier,
      code: widget.args.code,
      newPassword: _newPasswordController.text,
    );

    if (!mounted) return;
    if (message == null) {
      if (authProvider.errorMessage != null) {
        showRecoveryFeedback(context, authProvider.errorMessage!, isError: true);
      }
      return;
    }

    HapticFeedback.mediumImpact();
    authProvider.setRecoveredIdentifier(widget.args.identifier);
    setState(() => _resetComplete = true);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final accountDisplay = widget.args.maskedEmail ?? widget.args.identifier;
    final passwordsMatch = _passwordInput.length >= 8 &&
        _confirmPasswordInput.isNotEmpty &&
        _confirmPasswordInput == _passwordInput;

    return AuthCardScaffold(
      eyebrow: _resetComplete ? 'ALL SET' : 'NEW PASSWORD',
      title: _resetComplete ? 'Password Updated!' : 'Create New Password',
      subtitle: _resetComplete
          ? 'Your JobMatch Cambodia password has been\nchanged safely and is ready to use.'
          : 'Choose a strong password for\n$accountDisplay.',
      onBack: _handleBack,
      showSwitchRow: !_resetComplete,
      switchPrompt: 'Remembered your password?',
      switchActionLabel: 'Log In',
      onSwitchAction: _returnToLogin,
      formContent: AnimatedSize(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, anim) {
            return FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0.08, 0),
                  end: Offset.zero,
                ).animate(anim),
                child: child,
              ),
            );
          },
          child: _resetComplete
              ? RecoverySuccessView(
                  accountLabel: widget.args.identifier,
                  onReturnToLogin: _returnToLogin,
                )
              : Form(
                  key: _formKey,
                  child: Column(
                    key: const ValueKey('password_form'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AuthPillField(
                        controller: _newPasswordController,
                        hintText: 'New password (min 8 chars)',
                        prefixIcon: Icons.lock_outline_rounded,
                        obscureText: _obscurePassword,
                        onChanged: (value) =>
                            setState(() => _passwordInput = value),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: AppColors.textMuted,
                            size: 20,
                          ),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                        validator: Validators.validatePassword,
                      ),
                      PasswordStrengthMeter(password: _passwordInput),
                      const SizedBox(height: 14),
                      AuthPillField(
                        controller: _confirmPasswordController,
                        hintText: 'Confirm new password',
                        prefixIcon: passwordsMatch
                            ? Icons.verified_rounded
                            : Icons.verified_outlined,
                        prefixIconColor:
                            passwordsMatch ? AppColors.primary : null,
                        obscureText: _obscureConfirm,
                        textInputAction: TextInputAction.done,
                        onChanged: (value) =>
                            setState(() => _confirmPasswordInput = value),
                        onFieldSubmitted: (_) => _submitReset(),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureConfirm
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: AppColors.textMuted,
                            size: 20,
                          ),
                          onPressed: () => setState(
                            () => _obscureConfirm = !_obscureConfirm,
                          ),
                        ),
                        validator: (val) => Validators.validateConfirmPassword(
                          val,
                          _newPasswordController.text,
                        ),
                      ),
                      const SizedBox(height: 24),
                      AuthGradientButton(
                        text: 'Reset Password',
                        isLoading: auth.isLoading,
                        onPressed: _submitReset,
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
