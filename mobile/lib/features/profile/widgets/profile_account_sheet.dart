import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/user_model.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../auth/providers/auth_provider.dart';
import '../../matching/providers/matching_provider.dart';
import 'setup_add_custom_sheet.dart';

/// Premium modal bottom sheet for editing candidate account details &
/// preferences: Full Name, Education, Preferred Location, and Expected Salary.
class ProfileAccountSheet extends StatefulWidget {
  final ProfileModel profile;
  final bool focusPreferences;

  const ProfileAccountSheet({
    super.key,
    required this.profile,
    this.focusPreferences = false,
  });

  static Future<bool?> show(
    BuildContext context, {
    required ProfileModel profile,
    bool focusPreferences = false,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ProfileAccountSheet(
        profile: profile,
        focusPreferences: focusPreferences,
      ),
    );
  }

  @override
  State<ProfileAccountSheet> createState() => _ProfileAccountSheetState();
}

class _ProfileAccountSheetState extends State<ProfileAccountSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _educationController;
  late final TextEditingController _salaryController;
  late String _location;
  bool _saving = false;
  String? _error;

  static const List<String> _defaultLocations = [
    'Phnom Penh',
    'Siem Reap',
    'Battambang',
    'Sihanoukville',
    'Kandal',
    'Kampot',
    'Remote',
  ];

  late List<String> _locations;
  static const List<int> _salaryPresets = [300, 500, 800, 1200];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile.fullName);
    _educationController =
        TextEditingController(text: widget.profile.education ?? '');
    _salaryController = TextEditingController(
      text: widget.profile.expectedSalary != null
          ? widget.profile.expectedSalary!.toStringAsFixed(0)
          : '',
    );
    _location = widget.profile.preferredLocation.isNotEmpty
        ? widget.profile.preferredLocation
        : 'Phnom Penh';
    _locations = List<String>.from(_defaultLocations);
    if (!_locations.any((l) => l.toLowerCase() == _location.toLowerCase())) {
      _locations.add(_location);
    }
  }

  Future<void> _addCustomLocation() async {
    final added = await showSetupAddSheet(
      context,
      title: 'Add Location',
      subtitle: 'Enter any Cambodian province, city, or preferred work area.',
      hintText: 'e.g. Takeo, Poipet, Kampong Cham',
      icon: Icons.location_on_outlined,
    );
    if (added == null || added.trim().isEmpty || !mounted) return;
    final clean = added.trim();
    setState(() {
      final existingIndex =
          _locations.indexWhere((l) => l.toLowerCase() == clean.toLowerCase());
      if (existingIndex == -1) {
        _locations.add(clean);
        _location = clean;
      } else {
        _location = _locations[existingIndex];
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _educationController.dispose();
    _salaryController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Please enter your full name.');
      return;
    }

    final salaryText = _salaryController.text.trim();
    double? parsedSalary;
    if (salaryText.isNotEmpty) {
      parsedSalary = double.tryParse(salaryText);
      if (parsedSalary == null || parsedSalary < 0) {
        setState(() => _error = 'Enter a valid expected salary in USD.');
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final auth = context.read<AuthProvider>();
    final updated = widget.profile.copyWith(
      fullName: name,
      education: _educationController.text.trim().isEmpty
          ? null
          : _educationController.text.trim(),
      preferredLocation: _location,
      expectedSalary: parsedSalary,
    );

    final ok = await auth.updateProfile(updated);
    if (!mounted) return;
    if (ok) {
      HapticFeedback.lightImpact();
      try {
        context.read<MatchingProvider>().fetchRecommendations(force: true);
      } catch (_) {}
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = auth.errorMessage ?? 'Could not save account details.';
      });
    }
  }

  Widget _buildStyledInput({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    String? suffixText,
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
            suffixText: suffixText,
            suffixStyle: AppTextStyles.caption.copyWith(
              color: p.textSecondary,
              fontWeight: FontWeight.w600,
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

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom +
        MediaQuery.of(context).padding.bottom;
    final maxHeight = MediaQuery.of(context).size.height * 0.88;
    final currentSalary = int.tryParse(_salaryController.text.trim());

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
                    widget.focusPreferences
                        ? Icons.tune_rounded
                        : Icons.person_outline_rounded,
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
                        widget.focusPreferences
                            ? context.l10n.t(
                                'Career Preferences',
                                'ចំណង់ចំណូលចិត្តការងារ',
                              )
                            : context.l10n.myAccount,
                        style: AppTextStyles.h3.copyWith(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.l10n.t(
                          'Updates your profile and AI job matching',
                          'ធ្វើបច្ចុប្បន្នភាពប្រវត្តិរូប និងការណែនាំ AI',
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
              padding: EdgeInsets.fromLTRB(20, 18, 20, bottomInset + 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!widget.focusPreferences) ...[
                    _buildStyledInput(
                      controller: _nameController,
                      label: context.l10n.t('Full Name', 'ឈ្មោះពេញ'),
                      hint: context.l10n.t('Your full name', 'បញ្ចូលឈ្មោះពេញ'),
                      icon: Icons.badge_outlined,
                      keyboardType: TextInputType.name,
                    ),
                    const SizedBox(height: 16),
                    _buildStyledInput(
                      controller: _educationController,
                      label: context.l10n.t('Education', 'កម្រិតវប្បធម៌ / ការសិក្សា'),
                      hint: 'e.g. Computer Science, Year 4 (RUPP)',
                      icon: Icons.school_outlined,
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Preferred Location Pill Selector
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        size: 16,
                        color: p.accent,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        context.l10n.t('Preferred Location', 'ទីតាំងដែលចង់ធ្វើការ'),
                        style: AppTextStyles.caption.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 9,
                    children: [
                      ..._locations.map((loc) {
                        final selected =
                            _location.toLowerCase() == loc.toLowerCase();
                        final isRemote = loc == 'Remote';
                        return PressScale(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _location = loc);
                          },
                          pressedScale: 0.94,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: selected ? p.accent : p.surfaceSubtle,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: selected ? p.accent : p.border,
                              ),
                              boxShadow: selected
                                  ? [
                                      BoxShadow(
                                        color: p.accent.withValues(alpha: 0.24),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isRemote) ...[
                                  Icon(
                                    Icons.public_rounded,
                                    size: 14,
                                    color: selected
                                        ? Colors.white
                                        : p.textSecondary,
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Text(
                                  loc,
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 13,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color:
                                        selected ? Colors.white : p.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                      PressScale(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _addCustomLocation();
                        },
                        pressedScale: 0.94,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: p.accent.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.add_rounded,
                                size: 15,
                                color: p.accent,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                context.l10n.more,
                                style: AppTextStyles.caption.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: p.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Expected Salary with quick preset pills
                  _buildStyledInput(
                    controller: _salaryController,
                    label: context.l10n.t(
                      'Expected Salary (USD)',
                      'ប្រាក់ខែរំពឹងទុក (USD)',
                    ),
                    hint: 'e.g. 500',
                    icon: Icons.payments_outlined,
                    keyboardType: TextInputType.number,
                    suffixText: context.l10n.t('/ month', '/ ខែ'),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _salaryPresets.map((amount) {
                      final selected = currentSalary == amount;
                      return PressScale(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _salaryController.text = '$amount';
                          });
                        },
                        pressedScale: 0.94,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: selected ? p.accentSoft : p.surfaceSubtle,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: selected ? p.accent : p.border,
                            ),
                          ),
                          child: Text(
                            '\$$amount',
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: selected ? p.accent : p.textSecondary,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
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
                  const SizedBox(height: 22),

                  // Elevated gradient primary save CTA
                  PressScale(
                    onTap: _saving ? null : _save,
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
                      child: _saving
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
                                const Icon(
                                  Icons.check_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  context.l10n.saveChanges,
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
