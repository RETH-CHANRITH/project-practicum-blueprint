import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_text_styles.dart';
import '../models/profile_setup_options.dart';
import 'setup_add_custom_sheet.dart';
import 'setup_section_card.dart';
import 'setup_selectable_chip.dart';
import 'setup_step_title.dart';

/// Step 3 of 4: Preferred location card (`+ Add`) and symmetrical 3x2 salary grid card.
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
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 114),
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
          const SizedBox(height: 18),
          SetupSectionCard(
            title: 'Preferred Location',
            badgeText: 'Selected: $selectedLocation',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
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
          ),
          const SizedBox(height: 14),
          SetupSectionCard(
            title: 'Expected Monthly Salary',
            badgeText: 'Selected: $salaryLabel',
            child: GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 9,
                crossAxisSpacing: 9,
                mainAxisExtent: 62,
              ),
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final accentInk = isDark
        ? (Color.lerp(accent, Colors.white, 0.38) ?? accent)
        : accent;
    final accentDeep =
        Color.lerp(accent, const Color(0xFF0A2463), 0.22) ?? accent;
    final textSecondary = isDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);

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
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            gradient: isSelected
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [accent, accentDeep],
                  )
                : null,
            color: isSelected
                ? null
                : accent.withValues(alpha: isDark ? 0.16 : 0.08),
            border: Border.all(
              color: isSelected
                  ? Colors.transparent
                  : accentInk.withValues(alpha: isDark ? 0.42 : 0.28),
              width: 1.1,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.24),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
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
                    Icon(Icons.add_rounded, size: 14.5, color: accentInk),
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
                        color: isSelected ? Colors.white : accentInk,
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
                  fontSize: 10.8,
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.85)
                      : textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
