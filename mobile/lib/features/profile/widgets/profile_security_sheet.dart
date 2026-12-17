import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../auth/providers/auth_provider.dart';
import 'profile_floating_card.dart';

/// Premium 2-option Security & Login bottom sheet:
///   1. Change Password (current password + new password + confirm)
///   2. Change Email / Phone (email + phone number + current password confirm)
class ProfileSecuritySheet extends StatefulWidget {
  final int initialTab; // 0 = Change Password, 1 = Email & Phone

  const ProfileSecuritySheet({super.key, this.initialTab = 0});

  static Future<String?> show(BuildContext context, {int initialTab = 0}) {
    return showProfileFloatingCard<String>(
      context: context,
      barrierLabel: 'Security & Login',
      builder: (_) => ProfileSecuritySheet(initialTab: initialTab),
    );
  }

  @override
  State<ProfileSecuritySheet> createState() => _ProfileSecuritySheetState();
}

class _ProfileSecuritySheetState extends State<ProfileSecuritySheet> {
  late int _tabIndex;

  // Password controllers
  final _currentPwdController = TextEditingController();
  final _newPwdController = TextEditingController();
  final _confirmPwdController = TextEditingController();
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  // Contact controllers
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;
  final _contactPwdController = TextEditingController();
  bool _obscureContactPwd = true;

  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTab;
    final user = context.read<AuthProvider>().currentUser;
    _emailController = TextEditingController(text: user?.email ?? '');
    _phoneController = TextEditingController(text: user?.phoneNumber ?? '');
  }

  @override
  void dispose() {
    _currentPwdController.dispose();
    _newPwdController.dispose();
    _confirmPwdController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _contactPwdController.dispose();
    super.dispose();
  }

  Future<void> _submitPassword() async {
    final current = _currentPwdController.text;
    final next = _newPwdController.text;
    final confirm = _confirmPwdController.text;

    if (current.isEmpty) {
      setState(() => _error = 'Please enter your current password.');
      return;
    }
    if (next.length < 8) {
      setState(() => _error = 'New password must be at least 8 characters.');
      return;
    }
    if (next != confirm) {
      setState(() => _error = 'New passwords do not match.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final auth = context.read<AuthProvider>();
    final message = await auth.changePassword(
      currentPassword: current,
      newPassword: next,
    );
    if (!mounted) return;
    if (message != null) {
      HapticFeedback.lightImpact();
      Navigator.pop(context, message);
    } else {
      setState(() {
        _submitting = false;
        _error = auth.errorMessage ?? 'Could not update password.';
      });
    }
  }

  Future<void> _submitContact() async {
    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim();
    final pwd = _contactPwdController.text;

    if (email.isEmpty && phone.isEmpty) {
      setState(() => _error = 'Enter a new email address or phone number.');
      return;
    }
    if (email.isNotEmpty && !email.contains('@')) {
      setState(() => _error = 'Please enter a valid email address.');
      return;
    }
    if (pwd.isEmpty) {
      setState(() => _error = 'Enter your current password to confirm.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final auth = context.read<AuthProvider>();
    final ok = await auth.updateContact(
      email: email.isEmpty ? null : email,
      phoneNumber: phone.isEmpty ? null : phone,
      currentPassword: pwd,
    );
    if (!mounted) return;
    if (ok) {
      HapticFeedback.lightImpact();
      Navigator.pop(context, 'Email & phone updated successfully!');
    } else {
      setState(() {
        _submitting = false;
        _error = auth.errorMessage ?? 'Could not update email or phone.';
      });
    }
  }

  Widget _buildInput({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool obscure = false,
    VoidCallback? onToggleObscure,
    TextInputType keyboardType = TextInputType.text,
  }) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyles.caption.copyWith(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: p.textSecondary,
          ),
        ),
        const SizedBox(height: 7),
        TextField(
          controller: controller,
          obscureText: obscure,
          keyboardType: keyboardType,
          style: AppTextStyles.bodyMedium.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: p.textPrimary,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppTextStyles.body.copyWith(
              color: p.textMuted,
            ),
            prefixIcon: Icon(icon, size: 20, color: p.accent),
            suffixIcon: onToggleObscure == null
                ? null
                : IconButton(
                    onPressed: onToggleObscure,
                    icon: Icon(
                      obscure
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 19,
                      color: p.textSecondary,
                    ),
                  ),
            filled: true,
            fillColor: p.surfaceSubtle,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 15,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: p.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: p.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: p.accent,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSegmentedTabs() {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          _SegmentButton(
            label: context.l10n.t('Change Password', 'ប្តូរពាក្យសម្ងាត់'),
            icon: Icons.lock_outline_rounded,
            selected: _tabIndex == 0,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _tabIndex = 0;
                _error = null;
              });
            },
          ),
          const SizedBox(width: 4),
          _SegmentButton(
            label: context.l10n.t('Email & Phone', 'អ៊ីមែល និងទូរស័ព្ទ'),
            icon: Icons.contact_mail_outlined,
            selected: _tabIndex == 1,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _tabIndex = 1;
                _error = null;
              });
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom +
        MediaQuery.of(context).padding.bottom;
    final maxHeight = MediaQuery.of(context).size.height * 0.88;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: p.border,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.accentSoft,
                  ),
                  child: Icon(
                    Icons.shield_outlined,
                    color: p.accent,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.securityLogin,
                        style: AppTextStyles.h3.copyWith(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.l10n.securityLoginSub,
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                PressScale(
                  onTap: () => Navigator.pop(context),
                  pressedScale: 0.90,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.surfaceSubtle,
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 19,
                      color: p.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: p.divider),
          Flexible(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset + 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSegmentedTabs(),
                  const SizedBox(height: 18),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    child: _tabIndex == 0
                        ? Column(
                            key: const ValueKey('tab_password'),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildInput(
                                controller: _currentPwdController,
                                label: 'Current Password',
                                hint: 'Enter current password',
                                icon: Icons.lock_outline_rounded,
                                obscure: _obscureCurrent,
                                onToggleObscure: () => setState(
                                  () => _obscureCurrent = !_obscureCurrent,
                                ),
                              ),
                              const SizedBox(height: 14),
                              _buildInput(
                                controller: _newPwdController,
                                label: 'New Password',
                                hint: 'At least 8 characters',
                                icon: Icons.vpn_key_outlined,
                                obscure: _obscureNew,
                                onToggleObscure: () => setState(
                                  () => _obscureNew = !_obscureNew,
                                ),
                              ),
                              const SizedBox(height: 14),
                              _buildInput(
                                controller: _confirmPwdController,
                                label: 'Confirm New Password',
                                hint: 'Re-enter new password',
                                icon: Icons.check_circle_outline_rounded,
                                obscure: _obscureConfirm,
                                onToggleObscure: () => setState(
                                  () => _obscureConfirm = !_obscureConfirm,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: () {
                                    Navigator.pop(context);
                                    Navigator.pushNamed(
                                      context,
                                      AppRouter.forgotPassword,
                                    );
                                  },
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 4,
                                    ),
                                  ),
                                  child: Text(
                                    context.l10n.t(
                                      'Forgot current password?',
                                      'ភ្លេចពាក្យសម្ងាត់បច្ចុប្បន្ន?',
                                    ),
                                    style: AppTextStyles.caption.copyWith(
                                      color: p.accent,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Column(
                            key: const ValueKey('tab_contact'),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildInput(
                                controller: _emailController,
                                label: 'Email Address',
                                hint: 'you@example.com',
                                icon: Icons.email_outlined,
                                keyboardType: TextInputType.emailAddress,
                              ),
                              const SizedBox(height: 14),
                              _buildInput(
                                controller: _phoneController,
                                label: 'Phone Number',
                                hint: '+855 12 345 678',
                                icon: Icons.phone_outlined,
                                keyboardType: TextInputType.phone,
                              ),
                              const SizedBox(height: 14),
                              _buildInput(
                                controller: _contactPwdController,
                                label: 'Confirm with Current Password',
                                hint: 'Enter your current password',
                                icon: Icons.lock_outline_rounded,
                                obscure: _obscureContactPwd,
                                onToggleObscure: () => setState(
                                  () => _obscureContactPwd =
                                      !_obscureContactPwd,
                                ),
                              ),
                            ],
                          ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        _error!,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  PressScale(
                    onTap: _submitting
                        ? null
                        : (_tabIndex == 0 ? _submitPassword : _submitContact),
                    pressedScale: 0.98,
                    child: Container(
                      width: double.infinity,
                      height: 54,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            p.accent,
                            Color.lerp(p.accent, Colors.white, 0.16)!,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: p.accent.withValues(alpha: 0.28),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: _submitting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white,
                              ),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _tabIndex == 0
                                      ? Icons.lock_reset_rounded
                                      : Icons.check_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _tabIndex == 0
                                      ? context.l10n.t(
                                          'Update Password',
                                          'ធ្វើបច្ចុប្បន្នភាពពាក្យសម្ងាត់',
                                        )
                                      : context.l10n.t(
                                          'Save Email & Phone',
                                          'រក្សាទុកអ៊ីមែល និងទូរស័ព្ទ',
                                        ),
                                  style: AppTextStyles.bodyMedium.copyWith(
                                    color: Colors.white,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Expanded(
      child: PressScale(
        onTap: onTap,
        pressedScale: 0.96,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? p.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(13),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: p.accent.withValues(alpha: 0.22),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : p.textSecondary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : p.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
