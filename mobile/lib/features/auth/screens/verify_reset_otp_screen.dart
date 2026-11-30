import 'dart:async';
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
import '../widgets/otp_pin_input.dart';
import '../widgets/recovery_feedback.dart';

/// SCR-02B: Step 2 of Password Recovery — Dedicated 6-digit Email OTP verification screen.
class VerifyResetOtpScreen extends StatefulWidget {
  final PasswordResetOtpArgs args;

  const VerifyResetOtpScreen({super.key, required this.args});

  @override
  State<VerifyResetOtpScreen> createState() => _VerifyResetOtpScreenState();
}

class _VerifyResetOtpScreenState extends State<VerifyResetOtpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();

  String? _maskedEmail;
  int _resendCooldown = 60;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    _maskedEmail = widget.args.maskedEmail;
    _startResendCooldown();
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  void _startResendCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _resendCooldown = 60);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _resendCooldown <= 1) {
        timer.cancel();
        if (mounted) setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown--);
      }
    });
  }

  void _handleBack() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacementNamed(context, AppRouter.forgotPassword);
    }
  }

  Future<void> _resendCode() async {
    final authProvider = context.read<AuthProvider>();
    final result = await authProvider.requestPasswordReset(
      widget.args.identifier,
    );

    if (!mounted) return;
    if (result == null) {
      if (authProvider.errorMessage != null) {
        showRecoveryFeedback(context, authProvider.errorMessage!, isError: true);
      }
      return;
    }

    HapticFeedback.lightImpact();
    setState(() => _maskedEmail = result.maskedEmail ?? _maskedEmail);
    _startResendCooldown();
    showRecoveryFeedback(
      context,
      result.maskedEmail != null
          ? 'New 6-digit code sent to ${result.maskedEmail}'
          : result.message,
    );
  }

  Future<void> _verifyAndContinue() async {
    if (!_formKey.currentState!.validate()) return;

    final code = _codeController.text.trim();
    final authProvider = context.read<AuthProvider>();
    final isValid = await authProvider.verifyResetOtp(
      identifier: widget.args.identifier,
      code: code,
    );

    if (!mounted) return;
    if (!isValid) {
      showRecoveryFeedback(
        context,
        authProvider.errorMessage ?? 'Invalid or expired verification code.',
        isError: true,
      );
      return;
    }

    HapticFeedback.mediumImpact();
    final recovered = await Navigator.pushNamed(
      context,
      AppRouter.resetPassword,
      arguments: ResetPasswordArgs(
        identifier: widget.args.identifier,
        maskedEmail: _maskedEmail,
        code: code,
      ),
    );

    if (mounted && recovered is String && recovered.isNotEmpty) {
      Navigator.pop(context, recovered);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return AuthCardScaffold(
      eyebrow: 'VERIFICATION',
      title: 'Enter Reset Code',
      subtitle: _maskedEmail != null
          ? 'We sent a 6-digit verification code to\n$_maskedEmail. Enter it below to continue.'
          : 'If your account matches, enter the 6-digit\nverification code sent to your email.',
      onBack: _handleBack,
      switchPrompt: 'Wrong account?',
      switchActionLabel: 'Change',
      onSwitchAction: _handleBack,
      formContent: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Icon(
                      Icons.mark_email_read_outlined,
                      size: 16,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.args.identifier,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodySmall.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        if (_maskedEmail != null)
                          Text(
                            'Code delivered to $_maskedEmail',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 11.5,
                              color: AppColors.secondaryDark,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '6-Digit Code',
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: _resendCooldown > 0
                      ? Container(
                          key: const ValueKey('cooldown'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariant,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.schedule_rounded,
                                size: 12.5,
                                color: AppColors.textMuted,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Resend in ${_resendCooldown}s',
                                style: AppTextStyles.caption.copyWith(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        )
                      : TextButton.icon(
                          key: const ValueKey('resend_ready'),
                          onPressed: auth.isLoading ? null : _resendCode,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.refresh_rounded, size: 14),
                          label: Text(
                            'Resend code',
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            OtpPinInput(
              controller: _codeController,
              validator: Validators.validateOtpCode,
            ),
            const SizedBox(height: 26),
            AuthGradientButton(
              text: 'Verify Code',
              isLoading: auth.isLoading,
              onPressed: _verifyAndContinue,
            ),
          ],
        ),
      ),
    );
  }
}
