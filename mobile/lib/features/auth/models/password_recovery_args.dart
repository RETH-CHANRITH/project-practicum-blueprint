/// Route arguments passed from ForgotPasswordScreen to VerifyResetOtpScreen.
class PasswordResetOtpArgs {
  final String identifier;
  final String? maskedEmail;

  const PasswordResetOtpArgs({
    required this.identifier,
    this.maskedEmail,
  });
}

/// Route arguments passed from VerifyResetOtpScreen to ResetPasswordScreen.
class ResetPasswordArgs {
  final String identifier;
  final String? maskedEmail;
  final String code;

  const ResetPasswordArgs({
    required this.identifier,
    this.maskedEmail,
    required this.code,
  });
}
