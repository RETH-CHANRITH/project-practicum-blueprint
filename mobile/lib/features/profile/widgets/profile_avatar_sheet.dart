import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../auth/providers/auth_provider.dart';
import 'profile_floating_card.dart';

/// Real-time Profile Photo picker sheet: choose from Gallery, take a Camera
/// photo, or remove current photo — updates the Profile avatar immediately.
class ProfileAvatarSheet extends StatefulWidget {
  final bool hasCustomAvatar;

  const ProfileAvatarSheet({
    super.key,
    required this.hasCustomAvatar,
  });

  static Future<bool?> show(
    BuildContext context, {
    required bool hasCustomAvatar,
  }) {
    return showProfileFloatingCard<bool>(
      context: context,
      barrierLabel: 'Profile Photo',
      builder: (_) => ProfileAvatarSheet(hasCustomAvatar: hasCustomAvatar),
    );
  }

  @override
  State<ProfileAvatarSheet> createState() => _ProfileAvatarSheetState();
}

class _ProfileAvatarSheetState extends State<ProfileAvatarSheet> {
  final ImagePicker _picker = ImagePicker();
  bool _isUploading = false;
  String? _error;

  String _mimeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  Future<void> _pickAndUpload(ImageSource source) async {
    if (_isUploading) return;
    HapticFeedback.selectionClick();
    setState(() => _error = null);

    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 720,
        maxHeight: 720,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;

      setState(() => _isUploading = true);
      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      final auth = context.read<AuthProvider>();
      final ok = await auth.uploadAvatar(
        imageBase64: base64Encode(bytes),
        contentType: _mimeForPath(picked.path),
      );
      if (!mounted) return;

      if (ok) {
        HapticFeedback.lightImpact();
        Navigator.pop(context, true);
      } else {
        setState(() {
          _isUploading = false;
          _error = auth.errorMessage ?? 'Could not upload photo.';
        });
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        _isUploading = false;
        _error = e.message ?? 'Permission denied for camera or photos.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isUploading = false;
        _error = 'Could not read selected image.';
      });
    }
  }

  Future<void> _removePhoto() async {
    if (_isUploading) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isUploading = true;
      _error = null;
    });
    final auth = context.read<AuthProvider>();
    final ok = await auth.removeAvatar();
    if (!mounted) return;
    if (ok) {
      HapticFeedback.lightImpact();
      Navigator.pop(context, true);
    } else {
      setState(() {
        _isUploading = false;
        _error = auth.errorMessage ?? 'Could not remove photo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final isDark = p.isDark;
    final sheetBg = isDark ? const Color(0xFF0C1322) : const Color(0xFFF4F7FB);
    final cardBg = isDark ? const Color(0xFF131D31) : Colors.white;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 10, 20, bottomInset + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 4.5,
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.18)
                  : Colors.black.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 36,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  left: 0,
                  child: GestureDetector(
                    onTap: _isUploading ? null : () => Navigator.pop(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 6,
                      ),
                      child: Text(
                        l10n.cancel,
                        style: AppTextStyles.bodyMedium.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
                Text(
                  l10n.t('Profile Photo', 'រូបភាពប្រវត្តិរូប'),
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: p.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (_isUploading)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 28),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: p.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: p.accent,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.t('Updating photo...', 'កំពុងធ្វើបច្ចុប្បន្នភាពរូបភាព...'),
                    style: AppTextStyles.bodySmall.copyWith(
                      color: p.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: p.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _PhotoActionRow(
                    icon: Icons.photo_library_outlined,
                    label: l10n.t('Choose from Gallery', 'ជ្រើសរើសពីរូបភាព'),
                    subtitle: l10n.t(
                      'Pick a photo from your device',
                      'ជ្រើសរូបភាពពីទូរស័ព្ទរបស់អ្នក',
                    ),
                    accent: p.accent,
                    p: p,
                    onTap: () => _pickAndUpload(ImageSource.gallery),
                  ),
                  Divider(height: 1, color: p.divider, indent: 66),
                  _PhotoActionRow(
                    icon: Icons.camera_alt_outlined,
                    label: l10n.t('Take Photo', 'ថតរូបថ្មី'),
                    subtitle: l10n.t(
                      'Capture a new profile picture',
                      'ប្រើកាមេរ៉ាដើម្បីថតរូបប្រវត្តិរូប',
                    ),
                    accent: p.accent,
                    p: p,
                    onTap: () => _pickAndUpload(ImageSource.camera),
                  ),
                  if (widget.hasCustomAvatar) ...[
                    Divider(height: 1, color: p.divider, indent: 66),
                    _PhotoActionRow(
                      icon: Icons.delete_outline_rounded,
                      label: l10n.t('Remove Photo', 'លុបរូបភាពចេញ'),
                      subtitle: l10n.t(
                        'Revert back to initials avatar',
                        'ត្រឡប់ទៅអក្សរកាត់ឈ្មោះវិញ',
                      ),
                      accent: AppColors.error,
                      isDestructive: true,
                      p: p,
                      onTap: _removePhoto,
                    ),
                  ],
                ],
              ),
            ),

          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.10),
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
        ],
      ),
    );
  }
}

class _PhotoActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color accent;
  final bool isDestructive;
  final AppThemePalette p;
  final VoidCallback onTap;

  const _PhotoActionRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.accent,
    this.isDestructive = false,
    required this.p,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: onTap,
      pressedScale: 0.98,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: p.isDark ? 0.18 : 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: AppTextStyles.bodyMedium.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: isDestructive ? AppColors.error : p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTextStyles.caption.copyWith(
                      fontSize: 12,
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: p.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
