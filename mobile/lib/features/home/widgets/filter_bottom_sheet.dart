import 'package:flutter/material.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/custom_button.dart';

/// SCR-08: Filter Bottom Sheet for granular job search filtering.
class FilterBottomSheet extends StatefulWidget {
  final String? currentLocation;
  final String? currentCategory;
  final String? currentLevel;
  final void Function({
    String? location,
    String? category,
    String? level,
  }) onApply;

  const FilterBottomSheet({
    super.key,
    this.currentLocation,
    this.currentCategory,
    this.currentLevel,
    required this.onApply,
  });

  @override
  State<FilterBottomSheet> createState() => _FilterBottomSheetState();
}

class _FilterBottomSheetState extends State<FilterBottomSheet> {
  late String _location;
  late String _category;
  late String _level;

  final List<String> _locations = [
    'All',
    'Phnom Penh',
    'Siem Reap',
    'Battambang',
    'Sihanoukville',
    'Remote',
  ];

  final List<String> _categories = [
    'All',
    'Information Technology',
    'Finance & Accounting',
    'Banking',
    'Marketing',
    'Sales',
    'Human Resources',
    'Education',
    'Hospitality & Tourism',
  ];

  final List<String> _levels = [
    'All',
    'Internship',
    'Entry',
    'Junior',
    'Mid-level',
    'Senior',
  ];

  @override
  void initState() {
    super.initState();
    _location = widget.currentLocation ?? 'All';
    _category = widget.currentCategory ?? 'All';
    _level = widget.currentLevel ?? 'All';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppConstants.radiusLarge),
        ),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Filter Jobs', style: AppTextStyles.h2),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Divider(),
              const SizedBox(height: 12),

              // Location
              Text('Location', style: AppTextStyles.bodyMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _locations.map((loc) {
                  final isSelected = _location == loc;
                  return ChoiceChip(
                    label: Text(loc),
                    selected: isSelected,
                    onSelected: (val) => setState(() => _location = loc),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              // Category
              Text('Job Category', style: AppTextStyles.bodyMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _categories.map((cat) {
                  final isSelected = _category == cat;
                  return ChoiceChip(
                    label: Text(cat),
                    selected: isSelected,
                    onSelected: (val) => setState(() => _category = cat),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              // Experience Level
              Text('Experience Level', style: AppTextStyles.bodyMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _levels.map((lvl) {
                  final isSelected = _level == lvl;
                  return ChoiceChip(
                    label: Text(lvl),
                    selected: isSelected,
                    onSelected: (val) => setState(() => _level = lvl),
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: CustomButton(
                      text: 'Reset',
                      isOutlined: true,
                      onPressed: () {
                        setState(() {
                          _location = 'All';
                          _category = 'All';
                          _level = 'All';
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: CustomButton(
                      text: 'Apply Filters',
                      onPressed: () {
                        widget.onApply(
                          location: _location,
                          category: _category,
                          level: _level,
                        );
                        Navigator.pop(context);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
