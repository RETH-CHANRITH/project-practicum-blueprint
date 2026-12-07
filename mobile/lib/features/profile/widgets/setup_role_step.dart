import 'package:flutter/material.dart';
import 'setup_step_title.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../models/profile_setup_options.dart';
import 'setup_add_custom_sheet.dart';
import 'setup_selectable_chip.dart';

/// Step 1 of 4: Candidate full name and target job title chips with `+ Add` modal.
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
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 100),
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
          Text(
            'Full Name',
            style: AppTextStyles.bodyMedium.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: nameController,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.words,
            style: AppTextStyles.body.copyWith(fontSize: 15),
            decoration: InputDecoration(
              hintText: 'Full Name (e.g. Dara Sok)',
              prefixIcon: const Icon(
                Icons.person_outline_rounded,
                color: AppColors.primary,
                size: 20,
              ),
              filled: true,
              fillColor: AppColors.surface,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFE5ECF6)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFE5ECF6)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                    const BorderSide(color: AppColors.primary, width: 1.6),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Text(
                'Target Job Title',
                style: AppTextStyles.bodyMedium.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  selectedRole.trim().isNotEmpty
                      ? 'Selected: $selectedRole'
                      : 'Tap or + Add',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(
                    color: selectedRole.trim().isNotEmpty
                        ? AppColors.primary
                        : AppColors.textMuted,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ...ProfileSetupOptions.roles.map((role) {
                final isSelected = selectedRole.trim().toLowerCase() ==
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
        ],
      ),
    );
  }
}
