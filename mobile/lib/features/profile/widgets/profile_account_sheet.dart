import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/user_model.dart';
import '../../../data/services/secure_storage_service.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../auth/providers/auth_provider.dart';
import '../../matching/providers/matching_provider.dart';
import 'profile_floating_card.dart';
import 'setup_add_custom_sheet.dart';

/// Premium modal bottom sheet for editing candidate account details &
/// preferences: Full Name, Education, Preferred Location, and Expected Salary.
class ProfileAccountSheet extends StatefulWidget {
  final ProfileModel profile;
  final bool focusPreferences;
  final ValueChanged<String?>? onGenderChanged;

  const ProfileAccountSheet({
    super.key,
    required this.profile,
    this.focusPreferences = false,
    this.onGenderChanged,
  });

  static Future<bool?> show(
    BuildContext context, {
    required ProfileModel profile,
    bool focusPreferences = false,
    ValueChanged<String?>? onGenderChanged,
  }) {
    return showProfileFloatingCard<bool>(
      context: context,
      barrierLabel: 'My Account',
      builder: (_) => ProfileAccountSheet(
        profile: profile,
        focusPreferences: focusPreferences,
        onGenderChanged: onGenderChanged,
      ),
    );
  }

  @override
  State<ProfileAccountSheet> createState() => _ProfileAccountSheetState();
}

class _ProfileAccountSheetState extends State<ProfileAccountSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _educationController;
  final TextEditingController _bioController = TextEditingController();
  late final TextEditingController _minSalaryController;
  late final TextEditingController _maxSalaryController;
  DateTime? _birthday;
  String? _gender; // 'male' | 'female' | null
  late String _location;
  bool _saving = false;
  String? _error;

  static const List<String> _educationPresets = [
    'High School',
    'Associate Degree',
    "Bachelor's Degree",
    "Master's Degree",
    'PhD / Doctorate',
    'Vocational / Diploma',
  ];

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
  static const List<({int min, int? max, String label})> _salaryRangePresets = [
    (min: 250, max: 300, label: '\$250 - \$300'),
    (min: 300, max: 500, label: '\$300 - \$500'),
    (min: 500, max: 800, label: '\$500 - \$800'),
    (min: 800, max: 1200, label: '\$800 - \$1200'),
    (min: 1200, max: null, label: '\$1200+'),
  ];

  final _storage = SecureStorageService();

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile.fullName);
    _educationController =
        TextEditingController(text: widget.profile.education ?? '');
    _educationController.addListener(_onFieldTextChanged);
    if (widget.profile.bio != null && widget.profile.bio!.trim().isNotEmpty) {
      _bioController.text = widget.profile.bio!.trim();
    }
    if (widget.profile.dateOfBirth != null &&
        widget.profile.dateOfBirth!.trim().isNotEmpty) {
      _birthday = DateTime.tryParse(widget.profile.dateOfBirth!.trim());
    }
    if (widget.profile.gender != null &&
        widget.profile.gender!.trim().isNotEmpty) {
      _gender = widget.profile.gender!.trim().toLowerCase();
    }
    _minSalaryController = TextEditingController(
      text: widget.profile.expectedSalary != null
          ? widget.profile.expectedSalary!.toStringAsFixed(0)
          : '',
    );
    _maxSalaryController = TextEditingController();
    _minSalaryController.addListener(_onFieldTextChanged);
    _maxSalaryController.addListener(_onFieldTextChanged);
    _loadSavedExtras();

    _location = widget.profile.preferredLocation.isNotEmpty
        ? widget.profile.preferredLocation
        : 'Phnom Penh';
    _locations = List<String>.from(_defaultLocations);
    if (!_locations.any((l) => l.toLowerCase() == _location.toLowerCase())) {
      _locations.add(_location);
    }
  }

  void _onFieldTextChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadSavedExtras() async {
    try {
      final results = await Future.wait<dynamic>([
        _storage.getExpectedSalaryMax(widget.profile.userId),
        _storage.getBirthday(widget.profile.userId),
        _storage.getBio(widget.profile.userId),
        _storage.getGender(widget.profile.userId),
      ]);
      if (!mounted) return;
      final savedMax = results[0] as int?;
      final savedBirthday = results[1] as DateTime?;
      final savedBio = results[2] as String?;
      final savedGender = results[3] as String?;

      if (savedMax != null && _maxSalaryController.text.isEmpty) {
        final currentMin = int.tryParse(_minSalaryController.text.trim());
        if (currentMin == null || savedMax >= currentMin) {
          _maxSalaryController.text = '$savedMax';
        }
      }
      if (savedBio != null && _bioController.text.isEmpty) {
        _bioController.text = savedBio;
      }
      if ((savedBirthday != null && _birthday == null) ||
          (savedGender != null && _gender == null)) {
        setState(() {
          _birthday ??= savedBirthday;
          _gender ??= savedGender;
        });
      }
    } catch (_) {}
  }

  static const List<String> _monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _formatBirthday(DateTime dob) {
    return '${_monthNames[dob.month - 1]} ${dob.day}, ${dob.year}';
  }

  int _calculateAge(DateTime dob) {
    final now = DateTime.now();
    var age = now.year - dob.year;
    if (now.month < dob.month ||
        (now.month == dob.month && now.day < dob.day)) {
      age--;
    }
    return age;
  }

  Future<void> _openBirthdayPicker() async {
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    final now = DateTime.now();
    final minDate = DateTime(1950, 1, 1);
    final maxDate = DateTime(now.year - 14, now.month, now.day);
    var tempDate = _birthday ?? DateTime(2002, 1, 1);
    if (tempDate.isBefore(minDate)) tempDate = minDate;
    if (tempDate.isAfter(maxDate)) tempDate = maxDate;

    final p = context.palette;
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (popupContext) {
        return Material(
          color: Colors.transparent,
          child: Container(
            height: 310,
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: p.border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: Row(
                      children: [
                        TextButton(
                          onPressed: () {
                            if (_birthday != null) {
                              setState(() => _birthday = null);
                            }
                            Navigator.pop(popupContext);
                          },
                          child: Text(
                            _birthday != null
                                ? context.l10n.t('Clear', 'លុប')
                                : context.l10n.t('Cancel', 'បោះបង់'),
                            style: AppTextStyles.bodyMedium.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _birthday != null
                                  ? AppColors.error
                                  : p.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            context.l10n.t('Date of Birth', 'ថ្ងៃខែឆ្នាំកំណើត'),
                            textAlign: TextAlign.center,
                            style: AppTextStyles.bodyMedium.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: p.textPrimary,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            setState(() => _birthday = tempDate);
                            Navigator.pop(popupContext);
                          },
                          child: Text(
                            context.l10n.t('Done', 'រួចរាល់'),
                            style: AppTextStyles.bodyMedium.copyWith(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: p.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: p.divider),
                  Expanded(
                    child: CupertinoTheme(
                      data: CupertinoThemeData(
                        brightness: Theme.of(context).brightness,
                        textTheme: CupertinoTextThemeData(
                          dateTimePickerTextStyle: TextStyle(
                            color: p.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      child: CupertinoDatePicker(
                        mode: CupertinoDatePickerMode.date,
                        initialDateTime: tempDate,
                        minimumDate: minDate,
                        maximumDate: maxDate,
                        onDateTimeChanged: (d) => tempDate = d,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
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
    _educationController.removeListener(_onFieldTextChanged);
    _educationController.dispose();
    _bioController.dispose();
    _minSalaryController.removeListener(_onFieldTextChanged);
    _maxSalaryController.removeListener(_onFieldTextChanged);
    _minSalaryController.dispose();
    _maxSalaryController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Please enter your full name.');
      return;
    }

    final minText = _minSalaryController.text.trim();
    final maxText = _maxSalaryController.text.trim();
    double? parsedMin;
    double? parsedMax;

    if (minText.isNotEmpty) {
      parsedMin = double.tryParse(minText);
      if (parsedMin == null || parsedMin < 0) {
        setState(() => _error = 'Enter a valid minimum salary in USD.');
        return;
      }
    }
    if (maxText.isNotEmpty) {
      parsedMax = double.tryParse(maxText);
      if (parsedMax == null || parsedMax < 0) {
        setState(() => _error = 'Enter a valid maximum salary in USD.');
        return;
      }
    }
    if (parsedMin != null && parsedMax != null && parsedMax < parsedMin) {
      setState(
        () => _error = 'Max salary must be greater than or equal to Min salary.',
      );
      return;
    }

    final effectiveExpectedSalary = parsedMin ?? parsedMax;

    setState(() {
      _saving = true;
      _error = null;
    });

    String? formattedDob;
    if (_birthday != null) {
      final y = _birthday!.year.toString().padLeft(4, '0');
      final m = _birthday!.month.toString().padLeft(2, '0');
      final d = _birthday!.day.toString().padLeft(2, '0');
      formattedDob = '$y-$m-$d';
    }
    final cleanBio = _bioController.text.trim();

    final auth = context.read<AuthProvider>();
    final updated = widget.profile.copyWith(
      fullName: name,
      education: _educationController.text.trim().isEmpty
          ? null
          : _educationController.text.trim(),
      preferredLocation: _location,
      expectedSalary: effectiveExpectedSalary,
      dateOfBirth: formattedDob,
      gender: _gender,
      bio: cleanBio.isEmpty ? null : cleanBio,
    );

    final ok = await auth.updateProfile(updated);
    if (!mounted) return;
    if (ok) {
      try {
        await Future.wait([
          _storage.saveExpectedSalaryMax(
            widget.profile.userId,
            parsedMax?.round(),
          ),
          _storage.saveBirthday(
            widget.profile.userId,
            _birthday,
          ),
          _storage.saveBio(
            widget.profile.userId,
            _bioController.text,
          ),
          _storage.saveGender(
            widget.profile.userId,
            _gender,
          ),
        ]);
      } catch (_) {}
      if (!mounted) return;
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
    TextInputAction textInputAction = TextInputAction.done,
    String? suffixText,
    int? minLines,
    int maxLines = 1,
    int? maxLength,
  }) {
    final p = context.palette;
    final isMultiLine = maxLines > 1;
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
          textInputAction: textInputAction,
          textCapitalization: isMultiLine
              ? TextCapitalization.sentences
              : TextCapitalization.none,
          minLines: minLines ?? (isMultiLine ? 2 : 1),
          maxLines: maxLines,
          maxLength: maxLength,
          scrollPadding: const EdgeInsets.only(bottom: 140),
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
            counterStyle: AppTextStyles.caption.copyWith(
              fontSize: 11,
              color: p.textMuted,
            ),
            filled: true,
            fillColor: p.surfaceSubtle,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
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

  Widget _buildEducationSection() {
    final p = context.palette;
    final currentEdu = _educationController.text.trim().toLowerCase();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStyledInput(
          controller: _educationController,
          label: context.l10n.t('Education', 'កម្រិតវប្បធម៌ / ការសិក្សា'),
          hint: context.l10n.t(
            'Choose below or type (e.g. CS, Year 4 RUPP)',
            'ជ្រើសរើសខាងក្រោម ឬវាយបញ្ចូល',
          ),
          icon: Icons.school_outlined,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _educationPresets.map((preset) {
            final selected = currentEdu == preset.toLowerCase();
            return PressScale(
              onTap: () {
                HapticFeedback.selectionClick();
                _educationController.value = TextEditingValue(
                  text: preset,
                  selection: TextSelection.collapsed(offset: preset.length),
                );
              },
              pressedScale: 0.94,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7.5,
                ),
                decoration: BoxDecoration(
                  color: selected ? p.accent : p.surfaceSubtle,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: selected ? p.accent : p.border,
                    width: selected ? 1.4 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selected) ...[
                      const Icon(
                        Icons.check_rounded,
                        size: 13.5,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      preset,
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : p.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildGenderSelector() {
    final p = context.palette;
    final options = [
      (
        value: 'male',
        label: context.l10n.t('Male', 'ប្រុស'),
        icon: Icons.male_rounded,
      ),
      (
        value: 'female',
        label: context.l10n.t('Female', 'ស្រី'),
        icon: Icons.female_rounded,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              context.l10n.t('Gender', 'ភេទ'),
              style: AppTextStyles.caption.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: p.textSecondary,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              context.l10n.t('(Optional)', '(ជាជម្រើស)'),
              style: AppTextStyles.caption.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: p.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Row(
          children: options.map((opt) {
            final selected = _gender == opt.value;
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: opt.value == 'male' ? 10 : 0,
                ),
                child: PressScale(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    final nextGender = selected ? null : opt.value;
                    setState(() {
                      _gender = nextGender;
                    });
                    widget.onGenderChanged?.call(nextGender);
                    _storage.saveGender(widget.profile.userId, nextGender);
                  },
                  pressedScale: 0.96,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? p.accentSoft : p.surfaceSubtle,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selected ? p.accent : p.border,
                        width: selected ? 1.6 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          opt.icon,
                          size: 19,
                          color: selected ? p.accent : p.textSecondary,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          opt.label,
                          style: AppTextStyles.bodyMedium.copyWith(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: selected ? p.accent : p.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildBirthdayField() {
    final p = context.palette;
    final hasDob = _birthday != null;
    final age = hasDob ? _calculateAge(_birthday!) : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              context.l10n.t('Date of Birth', 'ថ្ងៃខែឆ្នាំកំណើត'),
              style: AppTextStyles.caption.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: p.textSecondary,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              context.l10n.t('(Optional)', '(ជាជម្រើស)'),
              style: AppTextStyles.caption.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: p.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        PressScale(
          onTap: _openBirthdayPicker,
          pressedScale: 0.985,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: p.surfaceSubtle,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.border),
            ),
            child: Row(
              children: [
                Icon(Icons.cake_outlined, size: 20, color: p.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    hasDob
                        ? _formatBirthday(_birthday!)
                        : context.l10n.t(
                            'Select your birthday',
                            'ជ្រើសរើសថ្ងៃខែឆ្នាំកំណើត',
                          ),
                    style: hasDob
                        ? AppTextStyles.bodyMedium.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: p.textPrimary,
                          )
                        : AppTextStyles.body.copyWith(
                            color: p.textMuted,
                          ),
                  ),
                ),
                if (age != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$age ${context.l10n.t('yrs', 'ឆ្នាំ')}',
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: p.accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: p.textMuted,
                ),
              ],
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
    final currentMin = int.tryParse(_minSalaryController.text.trim());
    final currentMax = int.tryParse(_maxSalaryController.text.trim());
    final salaryPreview = currentMin != null && currentMax != null
        ? '\$$currentMin - \$$currentMax / mo'
        : currentMin != null
            ? '\$$currentMin+ / mo'
            : currentMax != null
                ? 'Up to \$$currentMax / mo'
                : '';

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
                    _buildBirthdayField(),
                    const SizedBox(height: 16),
                    _buildGenderSelector(),
                    const SizedBox(height: 16),
                    _buildEducationSection(),
                    const SizedBox(height: 16),
                    _buildStyledInput(
                      controller: _bioController,
                      label: context.l10n.t(
                        'About Me (Optional)',
                        'អំពីខ្ញុំ (ជាជម្រើស)',
                      ),
                      hint: context.l10n.t(
                        'Short bio about your background & goals...',
                        'សរសេរខ្លីៗអំពីបទពិសោធន៍ និងគោលដៅការងារ...',
                      ),
                      icon: Icons.notes_rounded,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.done,
                      minLines: 2,
                      maxLines: 4,
                      maxLength: 200,
                    ),
                    const SizedBox(height: 14),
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

                  // Expected Salary Range (Min - Max USD / month) with range preset pills
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        context.l10n.t(
                          'Expected Salary Range (USD)',
                          'ចន្លោះប្រាក់ខែរំពឹងទុក (USD)',
                        ),
                        style: AppTextStyles.caption.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: p.textSecondary,
                        ),
                      ),
                      if (salaryPreview.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            salaryPreview,
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: p.accent,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _minSalaryController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          style: AppTextStyles.body.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: p.textPrimary,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Min (e.g. 250)',
                            hintStyle: AppTextStyles.body.copyWith(
                              fontSize: 13.5,
                              color: p.textMuted,
                            ),
                            prefixIcon: Icon(
                              Icons.payments_outlined,
                              size: 19,
                              color: p.accent,
                            ),
                            filled: true,
                            fillColor: p.surfaceSubtle,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 15,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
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
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          '–',
                          style: AppTextStyles.h3.copyWith(
                            color: p.textMuted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _maxSalaryController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          style: AppTextStyles.body.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: p.textPrimary,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Max (e.g. 300)',
                            hintStyle: AppTextStyles.body.copyWith(
                              fontSize: 13.5,
                              color: p.textMuted,
                            ),
                            suffixText: context.l10n.t('/mo', '/ខែ'),
                            suffixStyle: AppTextStyles.caption.copyWith(
                              color: p.textMuted,
                              fontWeight: FontWeight.w600,
                            ),
                            filled: true,
                            fillColor: p.surfaceSubtle,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 15,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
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
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _salaryRangePresets.map((preset) {
                      final selected = currentMin == preset.min &&
                          currentMax == preset.max;
                      return PressScale(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _minSalaryController.text = '${preset.min}';
                            _maxSalaryController.text =
                                preset.max != null ? '${preset.max}' : '';
                          });
                        },
                        pressedScale: 0.94,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: selected ? p.accentSoft : p.surfaceSubtle,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: selected ? p.accent : p.border,
                            ),
                          ),
                          child: Text(
                            preset.label,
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
