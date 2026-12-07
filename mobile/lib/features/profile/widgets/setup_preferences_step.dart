import 'package:flutter/material.dart';
import 'setup_step_title.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../models/profile_setup_options.dart';
import 'setup_add_custom_sheet.dart';
import 'setup_selectable_chip.dart';

/// Step 3 of 4: Preferred location pills (`+ Add`) and symmetrical 3x2 salary grid.
class SetupPreferencesStep extends StatelessWidget {
  final String selectedLocation;
  final double? selectedSalary;
  final ({double min, double? max})? customSalaryRange;
  final bool isCustomSalarySelected;
  final List<String> customLocations;
  final ValueChanged<String> onLocationChanged;
  final ValueChanged<double?> onSalaryChanged;
  final ValueChanged<String> onAddCustomLocation;
  final ValueChanged<({double min, double? max})> onAddCustomSalaryRange;

  const SetupPreferencesStep({
    super.key,
    required this.selectedLocation,
    required this.selectedSalary,
    required this.customSalaryRange,
    required this.isCustomSalarySelected,
    required this.customLocations,
    required this.onLocationChanged,
    required this.onSalaryChanged,
    required this.onAddCustomLocation,
    required this.onAddCustomSalaryRange,
  });

  Future<void> _openAddLocation(BuildContext context) async {
    final added = await showSetupAddSheet(
      context,
      title: 'Add Preferred Location',
      subtitle: 'Enter a province, city, or district in Cambodia.',
      hintText: 'e.g. Kampot, Takeo, Poipet',
      icon: Icons.location_on_outlined,
    );
    if (added != null && added.isNotEmpty) {
      onAddCustomLocation(added);
    }
  }

  Future<void> _openAddSalary(BuildContext context) async {
    final range = await showSetupSalaryRangeDialog(
      context,
      initialMin: customSalaryRange?.min,
      initialMax: customSalaryRange?.max,
    );
    if (range != null && range.min > 0) {
      onAddCustomSalaryRange(range);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasCustomSelected =
        isCustomSalarySelected && customSalaryRange != null;
    final salaryLabel = hasCustomSelected
        ? ProfileSetupOptions.formatSalaryRange(
            customSalaryRange!.min,
            customSalaryRange!.max,
          )
        : ProfileSetupOptions.labelForSalary(selectedSalary);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SetupStepTitle(
            icon: Icons.tune_rounded,
            eyebrow: 'Preferences',
            title: 'Location & salary',
            accent: 'expectations',
            subtitle: 'Prioritize jobs in your city and salary bracket.',
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Text(
                'Preferred Location',
                style: AppTextStyles.bodyMedium.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 14.5,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Selected: $selectedLocation',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ...ProfileSetupOptions.locations.map((loc) {
                return SetupSelectableChip(
                  label: loc,
                  icon: loc == 'Remote'
                      ? Icons.wifi_rounded
                      : Icons.location_on_outlined,
                  selected: selectedLocation == loc,
                  compact: true,
                  onTap: () => onLocationChanged(loc),
                );
              }),
              ...customLocations.map((loc) {
                return SetupSelectableChip(
                  label: loc,
                  icon: Icons.location_on_outlined,
                  selected: selectedLocation == loc,
                  compact: true,
                  onTap: () => onLocationChanged(loc),
                );
              }),
              SetupAddChip(
                label: 'Add',
                onTap: () => _openAddLocation(context),
              ),
            ],
          ),
          const SizedBox(height: 26),
          Row(
            children: [
              Text(
                'Expected Monthly Salary',
                style: AppTextStyles.bodyMedium.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 14.5,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Selected: $salaryLabel',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.85,
            children: [
              ...ProfileSetupOptions.salaryRanges.map((opt) {
                return SetupSelectableChip(
                  label: opt.label,
                  subtitle: opt.subtitle,
                  selected: !hasCustomSelected && selectedSalary == opt.value,
                  expand: true,
                  onTap: () => onSalaryChanged(opt.value),
                );
              }),
              _CustomSalaryGridTile(
                customRange: customSalaryRange,
                selected: hasCustomSelected,
                onTap: () => _openAddSalary(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CustomSalaryGridTile extends StatefulWidget {
  final ({double min, double? max})? customRange;
  final bool selected;
  final VoidCallback onTap;

  const _CustomSalaryGridTile({
    required this.customRange,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_CustomSalaryGridTile> createState() => _CustomSalaryGridTileState();
}

class _CustomSalaryGridTileState extends State<_CustomSalaryGridTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final hasCustomValue = widget.customRange != null;
    final isSelected = widget.selected && hasCustomValue;
    final label = hasCustomValue
        ? ProfileSetupOptions.formatSalaryRange(
            widget.customRange!.min,
            widget.customRange!.max,
          )
        : 'Custom';

    return AnimatedScale(
      scale: _pressed ? 0.96 : 1.0,
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: isSelected
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF0066E6),
                      AppColors.primary,
                    ],
                  )
                : null,
            color: isSelected
                ? null
                : AppColors.primaryLight.withValues(alpha: 0.65),
            border: Border.all(
              color: isSelected
                  ? Colors.transparent
                  : AppColors.primary.withValues(alpha: 0.35),
              width: 1.15,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.24),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!hasCustomValue) ...[
                    const Icon(
                      Icons.add_rounded,
                      size: 15,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 2),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: isSelected ? Colors.white : AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                hasCustomValue ? 'Tap to edit' : 'Custom range',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(
                  fontSize: 11,
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.85)
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
