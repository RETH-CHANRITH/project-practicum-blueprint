import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../providers/auth_provider.dart';
import 'social_brand_icons.dart';
import 'telegram_auth_sheet.dart';

enum _SocialProvider { facebook, google, telegram }

/// Shared "Sign in with" divider and Facebook / Google / Telegram OAuth buttons.
class SocialAuthSection extends StatefulWidget {
  final String label;
  final VoidCallback onAuthenticated;

  const SocialAuthSection({
    super.key,
    this.label = 'Sign in with',
    required this.onAuthenticated,
  });

  @override
  State<SocialAuthSection> createState() => _SocialAuthSectionState();
}

class _SocialAuthSectionState extends State<SocialAuthSection> {
  _SocialProvider? _busyProvider;

  Future<void> _handleSocialTap(_SocialProvider provider) async {
    if (_busyProvider != null) return;
    final auth = context.read<AuthProvider>();
    if (auth.isLoading) return;

    setState(() => _busyProvider = provider);
    bool success = false;
    try {
      switch (provider) {
        case _SocialProvider.facebook:
          success = await auth.loginWithFacebook();
        case _SocialProvider.google:
          success = await auth.loginWithGoogle();
        case _SocialProvider.telegram:
          success = await TelegramAuthSheet.show(context);
      }
    } finally {
      if (mounted) {
        setState(() => _busyProvider = null);
      }
    }

    if (!mounted) return;
    if (success) {
      widget.onAuthenticated();
    } else if (auth.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.errorMessage!),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final formBusy = context.select<AuthProvider, bool>((a) => a.isLoading);
    final disabled = _busyProvider != null || formBusy;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Expanded(
              child: Divider(
                color: Color(0xFFDCE3EE),
                thickness: 1,
                height: 1,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(
                widget.label,
                style: AppTextStyles.bodySmall.copyWith(
                  fontSize: 12.5,
                  color: const Color(0xFF7B8798),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const Expanded(
              child: Divider(
                color: Color(0xFFDCE3EE),
                thickness: 1,
                height: 1,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _SocialCircleButton(
              semanticLabel: 'Sign in with Facebook',
              isLoading: _busyProvider == _SocialProvider.facebook,
              disabled: disabled,
              spinnerColor: const Color(0xFF1877F2),
              onTap: () => _handleSocialTap(_SocialProvider.facebook),
              child: const FacebookBrandIcon(size: 46),
            ),
            const SizedBox(width: 24),
            _SocialCircleButton(
              semanticLabel: 'Sign in with Google',
              isLoading: _busyProvider == _SocialProvider.google,
              disabled: disabled,
              spinnerColor: AppColors.primary,
              onTap: () => _handleSocialTap(_SocialProvider.google),
              child: const GoogleBrandIcon(size: 46),
            ),
            const SizedBox(width: 24),
            _SocialCircleButton(
              semanticLabel: 'Sign in with Telegram',
              isLoading: _busyProvider == _SocialProvider.telegram,
              disabled: disabled,
              spinnerColor: const Color(0xFF24A1DE),
              onTap: () => _handleSocialTap(_SocialProvider.telegram),
              child: const TelegramBrandIcon(size: 46),
            ),
          ],
        ),
      ],
    );
  }
}

class _SocialCircleButton extends StatelessWidget {
  final String semanticLabel;
  final bool isLoading;
  final bool disabled;
  final Color spinnerColor;
  final VoidCallback onTap;
  final Widget child;

  const _SocialCircleButton({
    required this.semanticLabel,
    required this.isLoading,
    required this.disabled,
    required this.spinnerColor,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Tooltip(
        message: semanticLabel,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: disabled ? null : onTap,
            child: Opacity(
              opacity: disabled && !isLoading ? 0.55 : 1,
              child: SizedBox(
                width: 48,
                height: 48,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    child,
                    if (isLoading)
                      Container(
                        width: 46,
                        height: 46,
                        decoration: const BoxDecoration(
                          color: Color(0xDDFFFFFF),
                          shape: BoxShape.circle,
                        ),
                        padding: const EdgeInsets.all(12),
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: spinnerColor,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
