import 'dart:async';
import '../widgets/setup_page_transition.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/user_model.dart';
import '../../auth/providers/auth_provider.dart';
import '../../matching/providers/matching_provider.dart';
import '../models/profile_setup_options.dart';
import '../widgets/setup_action_button.dart';
import '../widgets/setup_experience_step.dart';
import '../widgets/setup_preferences_step.dart';
import '../widgets/setup_role_step.dart';
import '../widgets/setup_skills_step.dart';
import '../widgets/setup_step_header.dart';

/// SCR-07 (Onboarding Wizard): 4-step candidate profile setup shown once
/// after registration or first login when no skills have been saved yet.
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  static const int _totalSteps = 4;

  final PageController _pageController = PageController();
  final _nameController = TextEditingController();

  int _currentStep = 0;
  String _selectedRole = '';
  String _experienceLevel = 'entry';
  String? _education = "Bachelor's Degree";
  String _location = 'Phnom Penh';
  double? _expectedSalary;
  ({double min, double? max})? _customSalaryRange;
  bool _isCustomSalarySelected = false;
  List<String> _selectedSkills = [];

  final List<String> _customRoles = [];
  final List<String> _customExperiences = [];
  final List<String> _customEducations = [];
  final List<String> _customLocations = [];

  static bool _isPlaceholderRole(String role) {
    final normalized = role.trim().toLowerCase();
    return normalized.isEmpty ||
        normalized == 'candidate' ||
        normalized == 'job seeker';
  }

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthProvider>();
    final profile = auth.currentProfile;
    if (profile != null) {
      _nameController.text = profile.fullName;

      if (!_isPlaceholderRole(profile.preferredRole)) {
        _selectedRole = profile.preferredRole.trim();
        final presetMatch = ProfileSetupOptions.roles.any(
          (r) => r.label.toLowerCase() == _selectedRole.toLowerCase(),
        );
        if (!presetMatch) _customRoles.add(_selectedRole);
      }

      _experienceLevel = profile.experienceLevel;
      final isPresetExp = ProfileSetupOptions.experienceLevels
          .any((e) => e.value == _experienceLevel);
      if (!isPresetExp && _experienceLevel.trim().isNotEmpty) {
        _customExperiences.add(_experienceLevel);
      }

      if (profile.education != null && profile.education!.isNotEmpty) {
        _education = profile.education;
        if (!ProfileSetupOptions.educationLevels.contains(_education)) {
          _customEducations.add(_education!);
        }
      }

      if (profile.preferredLocation.isNotEmpty) {
        _location = profile.preferredLocation;
        if (!ProfileSetupOptions.locations.contains(_location)) {
          _customLocations.add(_location);
        }
      }

      _expectedSalary = profile.expectedSalary;
      if (_expectedSalary != null &&
          !ProfileSetupOptions.salaryRanges
              .any((s) => s.value == _expectedSalary)) {
        _customSalaryRange = (min: _expectedSalary!, max: null);
        _isCustomSalarySelected = true;
      }

      _selectedSkills = List<String>.from(profile.skills);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<AuthProvider>();
      if (provider.availableSkills.isEmpty) {
        unawaited(provider.fetchAvailableSkills());
      }
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          backgroundColor: isError ? AppColors.error : AppColors.secondaryDark,
          content: Text(message),
        ),
      );
  }

  void _goToStep(int step) {
    FocusScope.of(context).unfocus();
    setState(() => _currentStep = step);
    _pageController.animateToPage(
      step,
      duration: const Duration(milliseconds: 460),
      curve: Curves.easeInOutCubic,
    );
  }

  void _handleNext() {
    if (_currentStep == 0) {
      if (_nameController.text.trim().isEmpty) {
        _showSnack('Please enter your full name', isError: true);
        return;
      }
      if (_selectedRole.trim().isEmpty) {
        _showSnack('Please choose or add your target job title', isError: true);
        return;
      }
    }

    if (_currentStep < _totalSteps - 1) {
      _goToStep(_currentStep + 1);
    } else {
      _finishSetup();
    }
  }

  void _handleBack() {
    if (_currentStep > 0) {
      _goToStep(_currentStep - 1);
    }
  }

  void _handleSkip() {
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRouter.mainNav,
      (route) => false,
    );
  }

  Future<void> _finishSetup() async {
    if (_selectedSkills.isEmpty) {
      _showSnack(
        'Please add at least one skill to enable job matching',
        isError: true,
      );
      return;
    }

    final auth = context.read<AuthProvider>();
    final current = auth.currentProfile;
    final updated = current != null
        ? current.copyWith(
            fullName: _nameController.text.trim(),
            preferredRole: _selectedRole.trim(),
            experienceLevel: _experienceLevel,
            education: _education,
            preferredLocation: _location,
            expectedSalary: _expectedSalary,
            skills: _selectedSkills,
          )
        : ProfileModel(
            id: 0,
            userId: auth.currentUser?.id ?? 0,
            fullName: _nameController.text.trim(),
            preferredRole: _selectedRole.trim(),
            experienceLevel: _experienceLevel,
            education: _education,
            preferredLocation: _location,
            expectedSalary: _expectedSalary,
            skills: _selectedSkills,
          );

    final success = await auth.updateProfile(updated);
    if (!mounted) return;

    if (!success) {
      _showSnack(
        auth.errorMessage ?? 'Could not save profile. Please try again.',
        isError: true,
      );
      return;
    }

    try {
      unawaited(
        context.read<MatchingProvider>().fetchRecommendations(force: true),
      );
    } catch (_) {
      // Optional pre-warm skipped in isolated widget tests without MatchingProvider.
    }

    _showSnack('Profile saved! Generating your AI job matches.');
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRouter.mainNav,
      (route) => false,
    );
  }

  void _addCustomRole(String role) {
    final clean = role.trim();
    if (clean.isEmpty) return;
    setState(() {
      final presetMatch = ProfileSetupOptions.roles
          .where((r) => r.label.toLowerCase() == clean.toLowerCase())
          .firstOrNull;
      if (presetMatch != null) {
        _selectedRole = presetMatch.label;
      } else {
        final existingCustom = _customRoles
            .where((r) => r.toLowerCase() == clean.toLowerCase())
            .firstOrNull;
        if (existingCustom != null) {
          _selectedRole = existingCustom;
        } else {
          _customRoles.add(clean);
          _selectedRole = clean;
        }
      }
    });
  }

  void _addCustomEducation(String edu) {
    final clean = edu.trim();
    if (clean.isEmpty) return;
    setState(() {
      if (!ProfileSetupOptions.educationLevels
              .any((e) => e.toLowerCase() == clean.toLowerCase()) &&
          !_customEducations
              .any((e) => e.toLowerCase() == clean.toLowerCase())) {
        _customEducations.add(clean);
      }
      _education = clean;
    });
  }

  void _addCustomLocation(String loc) {
    final clean = loc.trim();
    if (clean.isEmpty) return;
    setState(() {
      if (!ProfileSetupOptions.locations
              .any((l) => l.toLowerCase() == clean.toLowerCase()) &&
          !_customLocations
              .any((l) => l.toLowerCase() == clean.toLowerCase())) {
        _customLocations.add(clean);
      }
      _location = clean;
    });
  }

  void _addCustomExperience(String exp) {
    final clean = exp.trim();
    if (clean.isEmpty) return;
    setState(() {
      final presetMatch = ProfileSetupOptions.experienceLevels
          .where((e) =>
              e.value.toLowerCase() == clean.toLowerCase() ||
              e.label.toLowerCase() == clean.toLowerCase())
          .firstOrNull;
      if (presetMatch != null) {
        _experienceLevel = presetMatch.value;
      } else {
        final existingCustom = _customExperiences
            .where((e) => e.toLowerCase() == clean.toLowerCase())
            .firstOrNull;
        if (existingCustom != null) {
          _experienceLevel = existingCustom;
        } else {
          _customExperiences.add(clean);
          _experienceLevel = clean;
        }
      }
    });
  }

  void _addCustomSalaryRange(({double min, double? max}) range) {
    setState(() {
      _customSalaryRange = range;
      _isCustomSalarySelected = true;
      _expectedSalary = range.min;
    });
  }

  void _toggleSkill(String skill) {
    setState(() {
      if (_selectedSkills.contains(skill)) {
        _selectedSkills.remove(skill);
      } else {
        _selectedSkills.add(skill);
      }
    });
  }

  void _addCustomSkill(String skill) {
    final clean = skill.trim();
    if (clean.isEmpty) return;
    setState(() {
      if (!_selectedSkills.any((s) => s.toLowerCase() == clean.toLowerCase())) {
        _selectedSkills.add(clean);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final catalog = auth.availableSkills.isNotEmpty
        ? auth.availableSkills
        : ProfileSetupOptions.fallbackSkills;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                SetupStepHeader(
                  currentStep: _currentStep,
                  totalSteps: _totalSteps,
                  onBack: _currentStep > 0 ? _handleBack : null,
                  onSkip: _handleSkip,
                ),
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      SetupRoleStep(
                        nameController: _nameController,
                        selectedRole: _selectedRole,
                        customRoles: _customRoles,
                        onRoleSelected: (val) =>
                            setState(() => _selectedRole = val),
                        onAddCustomRole: _addCustomRole,
                      ),
                      SetupExperienceStep(
                        selectedExperience: _experienceLevel,
                        selectedEducation: _education,
                        customExperiences: _customExperiences,
                        customEducations: _customEducations,
                        onExperienceChanged: (val) =>
                            setState(() => _experienceLevel = val),
                        onEducationChanged: (val) =>
                            setState(() => _education = val),
                        onAddCustomExperience: _addCustomExperience,
                        onAddCustomEducation: _addCustomEducation,
                      ),
                      SetupPreferencesStep(
                        selectedLocation: _location,
                        selectedSalary: _expectedSalary,
                        customSalaryRange: _customSalaryRange,
                        isCustomSalarySelected: _isCustomSalarySelected,
                        customLocations: _customLocations,
                        onLocationChanged: (val) =>
                            setState(() => _location = val),
                        onSalaryChanged: (val) => setState(() {
                          _isCustomSalarySelected = false;
                          _expectedSalary = val;
                        }),
                        onAddCustomLocation: _addCustomLocation,
                        onAddCustomSalaryRange: _addCustomSalaryRange,
                      ),
                      SetupSkillsStep(
                        availableSkills: catalog,
                        selectedSkills: _selectedSkills,
                        onToggleSkill: _toggleSkill,
                        onAddCustomSkill: _addCustomSkill,
                      ),
                    ]
                        .asMap()
                        .entries
                        .map(
                          (e) => SetupPageTransition(
                            controller: _pageController,
                            index: e.key,
                            child: e.value,
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.background.withValues(alpha: 0.0),
                      AppColors.background.withValues(alpha: 0.92),
                      AppColors.background,
                    ],
                    stops: const [0.0, 0.35, 1.0],
                  ),
                ),
                child: SetupActionButton(
                  label: _currentStep == _totalSteps - 1
                      ? 'Finish & Match Jobs'
                      : 'Next Step',
                  isLoading: auth.isLoading,
                  onPressed: _handleNext,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
