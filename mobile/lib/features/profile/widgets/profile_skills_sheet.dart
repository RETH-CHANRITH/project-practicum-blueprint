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
import 'profile_floating_card.dart';
import 'setup_add_custom_sheet.dart';

/// Premium modal bottom sheet for editing Preferred Role, Experience Level,
/// and multi-select Skills (enforces >= 1 skill per UJ-02 and refreshes AI Matches).
class ProfileSkillsSheet extends StatefulWidget {
  final ProfileModel profile;
  final List<String> availableSkills;

  const ProfileSkillsSheet({
    super.key,
    required this.profile,
    required this.availableSkills,
  });

  static Future<bool?> show(
    BuildContext context, {
    required ProfileModel profile,
    required List<String> availableSkills,
  }) {
    return showProfileFloatingCard<bool>(
      context: context,
      barrierLabel: 'My Skills & Role',
      builder: (_) => ProfileSkillsSheet(
        profile: profile,
        availableSkills: availableSkills,
      ),
    );
  }

  @override
  State<ProfileSkillsSheet> createState() => _ProfileSkillsSheetState();
}

class _ProfileSkillsSheetState extends State<ProfileSkillsSheet> {
  late final TextEditingController _roleController;
  final _customSkillController = TextEditingController();
  late String _experienceLevel;
  late List<String> _selectedSkills;
  bool _saving = false;
  String? _error;

  static const List<({String key, String label})> _defaultLevels = [
    (key: 'entry', label: 'Entry'),
    (key: 'junior', label: 'Junior'),
    (key: 'mid', label: 'Mid'),
    (key: 'senior', label: 'Senior'),
  ];

  late List<({String key, String label})> _levels;

  static const List<String> _fallbackSkills = [
    'Flutter',
    'Dart',
    'Python',
    'JavaScript',
    'SQL',
    'PostgreSQL',
    'REST API',
    'Git',
    'Docker',
    'UI/UX Design',
    'Accounting',
    'Sales',
    'Marketing',
    'English Communication',
  ];

  @override
  void initState() {
    super.initState();
    _roleController = TextEditingController(text: widget.profile.preferredRole);
    _experienceLevel = widget.profile.experienceLevel.isNotEmpty
        ? widget.profile.experienceLevel.toLowerCase()
        : 'entry';
    _levels = List<({String key, String label})>.from(_defaultLevels);
    if (!_levels.any((l) => l.key == _experienceLevel)) {
      final label = _experienceLevel.isNotEmpty
          ? '${_experienceLevel[0].toUpperCase()}${_experienceLevel.substring(1)}'
          : 'Entry';
      _levels.add((key: _experienceLevel, label: label));
    }
    _selectedSkills = List<String>.from(widget.profile.skills);
  }

  Future<void> _addCustomLevel() async {
    final added = await showSetupAddSheet(
      context,
      title: 'Add Experience Level',
      subtitle: 'Enter your career level (e.g. Internship, Lead, Manager).',
      hintText: 'e.g. Internship, Team Lead, Manager',
      icon: Icons.trending_up_rounded,
    );
    if (added == null || added.trim().isEmpty || !mounted) return;
    final cleanLabel = added.trim();
    final cleanKey = cleanLabel.toLowerCase();
    setState(() {
      if (!_levels.any((l) => l.key == cleanKey)) {
        _levels.add((key: cleanKey, label: cleanLabel));
      }
      _experienceLevel = cleanKey;
    });
  }

  @override
  void dispose() {
    _roleController.dispose();
    _customSkillController.dispose();
    super.dispose();
  }

  List<String> get _allChipOptions {
    final base = widget.availableSkills.isNotEmpty
        ? widget.availableSkills
        : _fallbackSkills;
    final set = <String>{..._selectedSkills, ...base};
    return set.toList();
  }

  void _toggleSkill(String skill) {
    HapticFeedback.selectionClick();
    setState(() {
      _error = null;
      if (_selectedSkills.contains(skill)) {
        _selectedSkills.remove(skill);
      } else {
        _selectedSkills.add(skill);
      }
    });
  }

  void _addCustomSkill() {
    final raw = _customSkillController.text.trim();
    if (raw.isEmpty) return;
    HapticFeedback.selectionClick();
    final exists =
        _selectedSkills.any((s) => s.toLowerCase() == raw.toLowerCase());
    setState(() {
      _error = null;
      if (!exists) _selectedSkills.insert(0, raw);
      _customSkillController.clear();
    });
  }

  Future<void> _save() async {
    if (_selectedSkills.isEmpty) {
      setState(
        () => _error = 'Please add at least one skill to enable job matching.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final auth = context.read<AuthProvider>();
    final updated = widget.profile.copyWith(
      preferredRole: _roleController.text.trim().isEmpty
          ? widget.profile.preferredRole
          : _roleController.text.trim(),
      experienceLevel: _experienceLevel,
      skills: _selectedSkills,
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
        _error = auth.errorMessage ?? 'Could not save skills right now.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maxHeight = MediaQuery.of(context).size.height * 0.88;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom +
        MediaQuery.of(context).padding.bottom;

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
                    Icons.auto_awesome_outlined,
                    color: p.accent,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.mySkillsRole,
                        style: AppTextStyles.h3.copyWith(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.l10n.isKhmer
                            ? 'បានជ្រើស ${_selectedSkills.length} ជំនាញ • សម្រាប់ AI ណែនាំ'
                            : '${_selectedSkills.length} selected • powers AI Recommendations',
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
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.t('Preferred Role', 'តួនាទីដែលចង់ធ្វើ'),
                    style: AppTextStyles.caption.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: p.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 7),
                  TextField(
                    controller: _roleController,
                    style: AppTextStyles.bodyMedium.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'e.g. Junior Flutter Developer, Accountant',
                      hintStyle: AppTextStyles.body.copyWith(
                        color: p.textMuted,
                      ),
                      prefixIcon: Icon(
                        Icons.work_outline_rounded,
                        size: 20,
                        color: p.accent,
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
                  const SizedBox(height: 18),
                  Text(
                    context.l10n.experienceLevel,
                    style: AppTextStyles.caption.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: p.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 8,
                    runSpacing: 9,
                    children: [
                      ..._levels.map((lvl) {
                        final selected = _experienceLevel == lvl.key;
                        return PressScale(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _experienceLevel = lvl.key);
                          },
                          pressedScale: 0.94,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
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
                            child: Text(
                              lvl.label,
                              style: AppTextStyles.caption.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: selected ? Colors.white : p.textPrimary,
                              ),
                            ),
                          ),
                        );
                      }),
                      PressScale(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _addCustomLevel();
                        },
                        pressedScale: 0.94,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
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
                  const SizedBox(height: 18),
                  Text(
                    context.l10n.skills,
                    style: AppTextStyles.caption.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: p.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _customSkillController,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _addCustomSkill(),
                          style: AppTextStyles.body.copyWith(
                            color: p.textPrimary,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Add a skill (e.g. Firebase, Figma)...',
                            hintStyle: AppTextStyles.caption.copyWith(
                              color: p.textMuted,
                            ),
                            prefixIcon: Icon(
                              Icons.add_circle_outline_rounded,
                              size: 19,
                              color: p.accent,
                            ),
                            filled: true,
                            fillColor: p.surfaceSubtle,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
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
                      ),
                      const SizedBox(width: 8),
                      PressScale(
                        onTap: _addCustomSkill,
                        pressedScale: 0.94,
                        child: Container(
                          height: 48,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            color: p.accent,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            context.l10n.t('Add', 'បន្ថែម'),
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 9,
                    children: _allChipOptions.map((skill) {
                      final selected = _selectedSkills.contains(skill);
                      return PressScale(
                        onTap: () => _toggleSkill(skill),
                        pressedScale: 0.94,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: selected ? p.accentSoft : p.surfaceSubtle,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: selected ? p.accent : p.border,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (selected) ...[
                                Icon(
                                  Icons.check_rounded,
                                  size: 14,
                                  color: p.accent,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Text(
                                skill,
                                style: AppTextStyles.caption.copyWith(
                                  fontSize: 12.5,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  color: selected ? p.accent : p.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, bottomInset + 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_error != null) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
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
                                Icons.auto_awesome_rounded,
                                color: Colors.white,
                                size: 19,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                context.l10n.t(
                                  'Save & Update AI Matches',
                                  'រក្សាទុក និងធ្វើបច្ចុប្បន្នភាព AI',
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
        ],
      ),
    );
  }
}
