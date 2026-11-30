import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/validators.dart';
import '../models/password_recovery_args.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_card_scaffold.dart';
import '../widgets/auth_gradient_button.dart';
import '../widgets/auth_pill_field.dart';
import '../widgets/recovery_feedback.dart';

/// SCR-02A: Step 1 of Password Recovery — Identify registered email or phone.
class ForgotPasswordScreen extends StatefulWidget {
  final String? initialIdentifier;

  const ForgotPasswordScreen({super.key, this.initialIdentifier});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _identifierController;
  String _identifierInput = '';

  @override
  void initState() {
    super.initState();
    final initial = widget.initialIdentifier?.trim() ?? '';
    _identifierController = TextEditingController(text: initial);
    _identifierInput = initial;
  }

  @override
  void dispose() {
    _identifierController.dispose();
    super.dispose();
  }

  void _handleBack() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacementNamed(context, AppRouter.login);
    }
  }

  Future<void> _sendResetCode() async {
    if (!_formKey.currentState!.validate()) return;

    final identifier = _identifierController.text.trim();
    final authProvider = context.read<AuthProvider>();
    final result = await authProvider.requestPasswordReset(identifier);

    if (!mounted) return;
    if (result == null) {
      if (authProvider.errorMessage != null) {
        showRecoveryFeedback(context, authProvider.errorMessage!, isError: true);
      }
      return;
    }

    HapticFeedback.lightImpact();
    showRecoveryFeedback(
      context,
      result.maskedEmail != null
          ? '6-digit reset code sent to ${result.maskedEmail}'
          : result.message,
    );

    final recovered = await Navigator.pushNamed(
      context,
      AppRouter.verifyResetOtp,
      arguments: PasswordResetOtpArgs(
        identifier: identifier,
        maskedEmail: result.maskedEmail,
      ),
    );

    if (mounted && recovered is String && recovered.isNotEmpty) {
      Navigator.pop(context, recovered);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final trimmed = _identifierInput.trim();
    final isEmailHint = trimmed.contains('@');
    final isPhoneHint = !isEmailHint &&
        trimmed.isNotEmpty &&
        RegExp(r'^[\d\+\s\-\(\)]+$').hasMatch(trimmed);

    final prefixIcon = isEmailHint
        ? Icons.alternate_email_rounded
        : isPhoneHint
            ? Icons.phone_iphone_rounded
            : Icons.person_outline_rounded;

    final String? detectedBadge = isEmailHint
        ? 'Email'
        : isPhoneHint
            ? 'Phone'
            : null;

    return AuthCardScaffold(
      eyebrow: 'ACCOUNT RECOVERY',
      title: 'Forgot Password?',
      subtitle:
          "Enter your registered email or phone number.\nWe'll send a 6-digit code to your linked email.",
      onBack: _handleBack,
      switchPrompt: 'Remembered your password?',
      switchActionLabel: 'Log In',
      onSwitchAction: _handleBack,
      formContent: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthPillField(
              controller: _identifierController,
              hintText: 'Email or phone number',
              prefixIcon: prefixIcon,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              onChanged: (v) => setState(() => _identifierInput = v),
              onFieldSubmitted: (_) => _sendResetCode(),
              suffixIcon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: detectedBadge != null
                    ? Padding(
                        key: ValueKey(detectedBadge),
                        padding: const EdgeInsets.only(right: 12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            detectedBadge,
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(key: ValueKey('none')),
              ),
              validator: Validators.validateEmailOrPhone,
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppColors.primaryLight.withValues(alpha: 0.72),
                    AppColors.secondaryLight.withValues(alpha: 0.42),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.14),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.mark_email_read_outlined,
                      size: 17,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Email OTP Delivery',
                          style: AppTextStyles.caption.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'A 6-digit code valid for 10 minutes will be delivered to the email linked to your account.',
                          style: AppTextStyles.caption.copyWith(
                            fontSize: 12,
                            height: 1.4,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            AuthGradientButton(
              text: 'Send Reset Code',
              isLoading: auth.isLoading,
              onPressed: _sendResetCode,
            ),
          ],
        ),
      ),
    );
  }
}
