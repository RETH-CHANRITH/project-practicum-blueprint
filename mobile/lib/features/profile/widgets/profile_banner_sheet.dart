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
import '../providers/preferences_provider.dart';
import 'profile_banner_templates.dart';
import 'profile_floating_card.dart';

/// Clean modal picker letting candidates customize their Profile Hero
/// background with either their own gallery photo OR 12 curated JobMatch templates.
class ProfileBannerSheet extends StatefulWidget {
  const ProfileBannerSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showProfileFloatingCard<void>(
      context: context,
      barrierLabel: 'Profile Background',
      builder: (_) => const ProfileBannerSheet(),
    );
  }

  @override
  State<ProfileBannerSheet> createState() => _ProfileBannerSheetState();
}

class _ProfileBannerSheetState extends State<ProfileBannerSheet> {
  final ImagePicker _picker = ImagePicker();
  bool _picking = false;

  Future<void> _pickCustomPhoto() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 900,
        maxHeight: 600,
        imageQuality: 72,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (!mounted || bytes.isEmpty) return;
      HapticFeedback.lightImpact();
      final prefs = context.read<PreferencesProvider>();
      final auth = context.read<AuthProvider>();
      await prefs.setCustomBannerBytes(bytes);
      // Sync custom background photo to backend server & PostgreSQL
      final mime = picked.path.toLowerCase().endsWith('.png')
          ? 'image/png'
          : picked.path.toLowerCase().endsWith('.webp')
          ? 'image/webp'
          : 'image/jpeg';
      auth.uploadBanner(imageBase64: base64Encode(bytes), contentType: mime);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.l10n.t(
                'Could not load photo. Please try another image.',
                'មិនអាចបើករូបភាពបានទេ សូមសាកល្បងរូបផ្សេង។',
              ),
            ),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final prefs = context.watch<PreferencesProvider>();
    final accentOpt = prefs.accentOption;
    final accentGradient = [
      accentOpt.deepColor,
      accentOpt.color,
      accentOpt.lightColor,
    ];
    final activeKey = prefs.profileBannerKey;
    final customBytes = prefs.customBannerBytes;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final maxHeight = MediaQuery.of(context).size.height * 0.80;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 38,
            height: 4.5,
            decoration: BoxDecoration(
              color: p.border,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.accentSoft,
                  ),
                  alignment: Alignment.center,
                  child: ProfileBannerIcon(size: 20, color: p.accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.t('Profile Background', 'ផ្ទៃខាងក្រោយប្រវត្តិរូប'),
                        style: AppTextStyles.h3.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.t(
                          'Upload your own photo or pick a JobMatch theme',
                          'ជ្រើសរើសរូបភាពផ្ទាល់ខ្លួន ឬគំរូផ្ទៃខាងក្រោយ',
                        ),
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
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.surfaceSubtle,
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 18,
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
                  // Custom Photo from Gallery card
                  PressScale(
                    onTap: _pickCustomPhoto,
                    pressedScale: 0.97,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: p.surfaceSubtle,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: activeKey == 'custom' ? p.accent : p.border,
                          width: activeKey == 'custom' ? 2 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(
                              width: 56,
                              height: 44,
                              child: customBytes != null
                                  ? Image.memory(
                                      customBytes,
                                      fit: BoxFit.cover,
                                      cacheWidth: 240,
                                    )
                                  : DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: p.accentSoft,
                                      ),
                                      child: Icon(
                                        Icons.add_photo_alternate_outlined,
                                        color: p.accent,
                                        size: 22,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  activeKey == 'custom' && customBytes != null
                                      ? l10n.t(
                                          'Custom Photo Active',
                                          'កំពុងប្រើរូបភាពផ្ទាល់ខ្លួន',
                                        )
                                      : l10n.t(
                                          'Choose Your Own Photo',
                                          'ជ្រើសរើសរូបភាពផ្ទាល់ខ្លួន',
                                        ),
                                  style: AppTextStyles.bodyMedium.copyWith(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: p.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _picking
                                      ? l10n.t(
                                          'Opening gallery...',
                                          'កំពុងបើកវិចិត្រសាល...',
                                        )
                                      : l10n.t(
                                          'Pick any photo from your gallery',
                                          'ជ្រើសរើសរូបភាពណាមួយពីទូរស័ព្ទ',
                                        ),
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 12,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (customBytes != null)
                            IconButton(
                              tooltip: l10n.t('Remove', 'លុប'),
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                prefs.clearCustomBanner();
                                try {
                                  context.read<AuthProvider>().removeBanner();
                                } catch (_) {}
                              },
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                                color: AppColors.error,
                              ),
                            )
                          else
                            Icon(
                              Icons.chevron_right_rounded,
                              color: p.textMuted,
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.t('JOBMATCH TEMPLATES', 'គំរូផ្ទៃខាងក្រោយ JOBMATCH'),
                    style: AppTextStyles.caption.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                      color: p.textMuted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  GridView.builder(
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: ProfileBannerTemplates.all.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 1.55,
                        ),
                    itemBuilder: (context, index) {
                      final tpl = ProfileBannerTemplates.all[index];
                      final selected = tpl.key == activeKey;
                      final colors = tpl.resolveColors(accentGradient);
                      final label = l10n.isKhmer ? tpl.labelKm : tpl.labelEn;

                      return PressScale(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          prefs.setProfileBanner(tpl.key);
                          try {
                            final auth = context.read<AuthProvider>();
                            final prof = auth.currentProfile;
                            if (prof != null) {
                              auth.updateProfile(
                                prof.copyWith(bannerTemplate: tpl.key),
                              );
                            }
                          } catch (_) {}
                        },
                        pressedScale: 0.95,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: selected ? p.accent : p.border,
                              width: selected ? 2.4 : 1.0,
                            ),
                            boxShadow: selected
                                ? [
                                    BoxShadow(
                                      color: p.accent.withValues(alpha: 0.24),
                                      blurRadius: 12,
                                      offset: const Offset(0, 5),
                                    ),
                                  ]
                                : null,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(15.5),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (tpl.assetPath != null) ...[
                                  Image.asset(
                                    tpl.assetPath!,
                                    fit: BoxFit.cover,
                                    cacheWidth: 540,
                                    alignment: const Alignment(0, -0.15),
                                  ),
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Colors.black.withValues(alpha: 0.16),
                                          Colors.black.withValues(alpha: 0.44),
                                        ],
                                      ),
                                    ),
                                  ),
                                ] else ...[
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: colors,
                                      ),
                                    ),
                                  ),
                                  CustomPaint(
                                    painter: ProfileBannerPatternPainter(
                                      templateKey: tpl.key,
                                      wave: 0.5,
                                      accentColor: accentOpt.color,
                                    ),
                                  ),
                                ],
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 28,
                                      height: 28,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white.withValues(
                                          alpha: 0.92,
                                        ),
                                        border: Border.all(
                                          color: Colors.white.withValues(
                                            alpha: 0.55,
                                          ),
                                          width: 2,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      width: 52,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.85,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      label,
                                      style: AppTextStyles.caption.copyWith(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white.withValues(
                                          alpha: 0.96,
                                        ),
                                        shadows: tpl.assetPath != null
                                            ? const [
                                                Shadow(
                                                  color: Colors.black54,
                                                  blurRadius: 6,
                                                ),
                                              ]
                                            : null,
                                      ),
                                    ),
                                  ],
                                ),
                                Positioned(
                                  top: 8,
                                  right: 8,
                                  child: AnimatedScale(
                                    scale: selected ? 1.0 : 0.0,
                                    duration: const Duration(milliseconds: 200),
                                    curve: Curves.easeOutBack,
                                    child: Container(
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white,
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: 0.22,
                                            ),
                                            blurRadius: 6,
                                          ),
                                        ],
                                      ),
                                      child: Icon(
                                        Icons.check_rounded,
                                        size: 14,
                                        color: p.accent,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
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
