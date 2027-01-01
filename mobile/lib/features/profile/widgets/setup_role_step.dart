import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';
import '../models/profile_setup_options.dart';
import 'setup_add_custom_sheet.dart';
import 'setup_section_card.dart';
import 'setup_selectable_chip.dart';
import 'setup_step_title.dart';

/// Step 1 of 4: Candidate full name and target job title cards with `+ Add` modal.
class SetupRoleStep extends StatelessWidget {
  final TextEditingController nameController;
  final String selectedRole;
  final List<String> customRoles;
  final ValueChanged<String> onRoleSelected;
  final ValueChanged<String> onAddCustomRole;

  const SetupRoleStep({
    super.key,
    required this.nameController,
    required this.selectedRole,
    required this.customRoles,
    required this.onRoleSelected,
    required this.onAddCustomRole,
  });

  Future<void> _openAddDialog(BuildContext context) async {
    final added = await showSetupAddSheet(
      context,
      title: 'Add Custom Job Title',
      subtitle: 'Enter the exact role you are looking for.',
      hintText: 'e.g. Data Analyst, Nurse, Barista',
      icon: Icons.work_outline_rounded,
    );
    if (added != null && added.isNotEmpty) {
      onAddCustomRole(added);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final inputFill = isDark
        ? const Color(0xFF172235)
        : const Color(0xFFF6F9FC);
    final inputBorder = isDark
        ? const Color(0xFF25354E)
        : const Color(0xFFE2EAF4);
    final textPrimary = isDark
        ? const Color(0xFFF1F5F9)
        : const Color(0xFF0F172A);
    final hintColor = isDark
        ? const Color(0xFF64748B)
        : const Color(0xFF94A3B8);
    final hasRole = selectedRole.trim().isNotEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 114),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SetupStepTitle(
            icon: Icons.flag_rounded,
            eyebrow: 'Career goal',
            title: 'What job are you',
            accent: 'looking for?',
            subtitle: 'Tell us your name and target career field.',
          ),
          const SizedBox(height: 18),
          SetupSectionCard(
            title: 'Full Name',
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: nameController,
              builder: (context, value, _) {
                final hasName = value.text.trim().isNotEmpty;
                return TextField(
                  controller: nameController,
                  textInputAction: TextInputAction.done,
                  textCapitalization: TextCapitalization.words,
                  style: AppTextStyles.body.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Full Name (e.g. Dara Sok)',
                    hintStyle: AppTextStyles.body.copyWith(
                      fontSize: 14.5,
                      color: hintColor,
                    ),
                    prefixIcon: Icon(
                      Icons.person_outline_rounded,
                      color: accent,
                      size: 20,
                    ),
                    suffixIcon: hasName
                        ? const Icon(
                            Icons.check_circle_rounded,
                            color: Color(0xFF10B981),
                            size: 19,
                          )
                        : null,
                    filled: true,
                    fillColor: inputFill,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(13),
                      borderSide: BorderSide(color: inputBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(13),
                      borderSide: BorderSide(color: inputBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(13),
                      borderSide: BorderSide(color: accent, width: 1.6),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          SetupSectionCard(
            title: 'Target Job Title',
            badgeText: hasRole ? 'Selected: $selectedRole' : 'Tap or + Add',
            badgeHighlighted: hasRole,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...ProfileSetupOptions.roles.map((role) {
                  final isSelected =
                      selectedRole.trim().toLowerCase() ==
                      role.label.toLowerCase();
                  return SetupSelectableChip(
                    label: role.label,
                    icon: role.icon,
                    selected: isSelected,
                    compact: true,
                    onTap: () => onRoleSelected(role.label),
                  );
                }),
                ...customRoles.map((custom) {
                  final isSelected =
                      selectedRole.trim().toLowerCase() == custom.toLowerCase();
                  return SetupSelectableChip(
                    label: custom,
                    icon: Icons.work_outline_rounded,
                    selected: isSelected,
                    compact: true,
                    onTap: () => onRoleSelected(custom),
                  );
                }),
                SetupAddChip(
                  label: 'Add',
                  onTap: () => _openAddDialog(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
