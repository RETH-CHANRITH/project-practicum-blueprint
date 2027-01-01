import 'package:flutter/material.dart';

import '../models/profile_setup_options.dart';
import 'setup_add_custom_sheet.dart';
import 'setup_section_card.dart';
import 'setup_selectable_chip.dart';
import 'setup_step_title.dart';

/// Step 2 of 4: Executive grouped experience level card and education card.
class SetupExperienceStep extends StatelessWidget {
  final String selectedExperience;
  final String? selectedEducation;
  final List<String> customExperiences;
  final List<String> customEducations;
  final ValueChanged<String> onExperienceChanged;
  final ValueChanged<String> onEducationChanged;
  final ValueChanged<String> onAddCustomExperience;
  final ValueChanged<String> onAddCustomEducation;

  const SetupExperienceStep({
    super.key,
    required this.selectedExperience,
    required this.selectedEducation,
    required this.customExperiences,
    required this.customEducations,
    required this.onExperienceChanged,
    required this.onEducationChanged,
    required this.onAddCustomExperience,
    required this.onAddCustomEducation,
  });

  static IconData _iconForExperience(String value) {
    switch (value) {
      case 'entry':
        return Icons.school_outlined;
      case 'junior':
        return Icons.trending_up_rounded;
      case 'mid':
        return Icons.workspace_premium_outlined;
      case 'senior':
        return Icons.military_tech_outlined;
      default:
        return Icons.work_outline_rounded;
    }
  }

  Future<void> _openAddExperience(BuildContext context) async {
    final added = await showSetupAddSheet(
      context,
      title: 'Add Custom Experience',
      subtitle: 'Enter your career level or years of experience.',
      hintText: 'e.g. Manager, Freelancer, Director',
      icon: Icons.workspace_premium_outlined,
    );
    if (added != null && added.isNotEmpty) {
      onAddCustomExperience(added);
    }
  }

  Future<void> _openAddEducation(BuildContext context) async {
    final added = await showSetupAddSheet(
      context,
      title: 'Add Education',
      subtitle: 'Enter your degree, diploma, or certification.',
      hintText: 'e.g. Vocational Diploma, PhD',
      icon: Icons.school_outlined,
    );
    if (added != null && added.isNotEmpty) {
      onAddCustomEducation(added);
    }
  }

  @override
  Widget build(BuildContext context) {
    final expLabel = ProfileSetupOptions.labelForExperience(selectedExperience);
    final eduLabel = selectedEducation ?? "Bachelor's Degree";

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 114),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SetupStepTitle(
            icon: Icons.workspace_premium_outlined,
            eyebrow: 'Background',
            title: 'Your experience',
            accent: '& education',
            subtitle:
                'Helps match seniority levels accurately across listings.',
          ),
          const SizedBox(height: 18),
          SetupSectionCard(
            title: 'Experience Level',
            badgeText: 'Selected: $expLabel',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...ProfileSetupOptions.experienceLevels.map((option) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: SetupOptionTile(
                      label: option.label,
                      subtitle: option.subtitle,
                      icon: _iconForExperience(option.value),
                      selected: selectedExperience == option.value,
                      onTap: () => onExperienceChanged(option.value),
                    ),
                  );
                }),
                ...customExperiences.map((custom) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: SetupOptionTile(
                      label: custom,
                      subtitle: 'Custom experience',
                      icon: Icons.work_outline_rounded,
                      selected:
                          selectedExperience.toLowerCase() ==
                          custom.toLowerCase(),
                      onTap: () => onExperienceChanged(custom),
                    ),
                  );
                }),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: SetupAddChip(
                    label: 'Add',
                    onTap: () => _openAddExperience(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SetupSectionCard(
            title: 'Education Level',
            badgeText: 'Selected: $eduLabel',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...ProfileSetupOptions.educationLevels.map((edu) {
                  return SetupSelectableChip(
                    label: edu,
                    selected: selectedEducation == edu,
                    compact: true,
                    onTap: () => onEducationChanged(edu),
                  );
                }),
                ...customEducations.map((edu) {
                  return SetupSelectableChip(
                    label: edu,
                    selected: selectedEducation == edu,
                    compact: true,
                    onTap: () => onEducationChanged(edu),
                  );
                }),
                SetupAddChip(
                  label: 'Add',
                  onTap: () => _openAddEducation(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
