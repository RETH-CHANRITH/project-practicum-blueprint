import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/custom_button.dart';
import 'filter_option_picker_sheet.dart';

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

  late final List<String> _locations;
  late final List<String> _categories;
  late final List<String> _levels;

  @override
  void initState() {
    super.initState();
    _location = _normalizeInitial(widget.currentLocation);
    _category = _normalizeInitial(widget.currentCategory);
    _level = _normalizeInitial(widget.currentLevel);

    _locations = _seedList(FilterCatalog.defaultLocations, _location);
    _categories = _seedList(FilterCatalog.defaultCategories, _category);
    _levels = _seedList(FilterCatalog.defaultLevels, _level);
  }

  String _normalizeInitial(String? raw) {
    final trimmed = raw?.trim() ?? '';
    return trimmed.isEmpty ? 'All' : trimmed;
  }

  List<String> _seedList(List<String> defaults, String initial) {
    final list = List<String>.from(defaults);
    if (initial != 'All' &&
        !list.any((item) => item.toLowerCase() == initial.toLowerCase())) {
      list.add(initial);
    }
    return list;
  }

  int get _activeCount {
    var count = 0;
    if (_location != 'All') count++;
    if (_category != 'All') count++;
    if (_level != 'All') count++;
    return count;
  }

  Future<void> _openMorePicker({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<String> catalog,
    required List<String> targetChips,
    required String selectedValue,
    required String hintText,
    required ValueChanged<String> onSelected,
  }) async {
    final picked = await showFilterOptionPicker(
      context,
      title: title,
      subtitle: subtitle,
      icon: icon,
      options: catalog,
      selectedValue: selectedValue,
      hintText: hintText,
    );
    if (!mounted || picked == null || picked.trim().isEmpty) return;

    final normalized = picked.trim();
    setState(() {
      final existingIndex = targetChips.indexWhere(
        (item) => item.toLowerCase() == normalized.toLowerCase(),
      );
      if (existingIndex == -1) {
        targetChips.add(normalized);
        onSelected(normalized);
      } else {
        onSelected(targetChips[existingIndex]);
      }
    });
  }

  void _resetAll() {
    HapticFeedback.selectionClick();
    setState(() {
      _location = 'All';
      _category = 'All';
      _level = 'All';
    });
  }

  Widget _buildSection({
    required String title,
    required List<String> chips,
    required String selectedValue,
    required ValueChanged<String> onChipSelected,
    required VoidCallback onMoreTap,
    required String moreSemanticsLabel,
  }) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTextStyles.bodyMedium.copyWith(
            fontWeight: FontWeight.w700,
            color: p.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...chips.map(
                  (item) => _FilterOptionChip(
                    label: item,
                    isSelected:
                        selectedValue.toLowerCase() == item.toLowerCase(),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => onChipSelected(item));
                    },
                  ),
                ),
                Semantics(
                  button: true,
                  excludeSemantics: true,
                  label: moreSemanticsLabel,
                  child: _FilterMoreChip(onTap: onMoreTap),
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
    final activeCount = _activeCount;
    final maxHeight = MediaQuery.of(context).size.height * 0.86;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppConstants.radiusLarge),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 4),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 12, 10),
                child: Row(
                  children: [
                    Text(
                      context.l10n.filterJobs,
                      style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                    ),
                    const SizedBox(width: 8),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      transitionBuilder: (child, anim) => ScaleTransition(
                        scale: anim,
                        child: FadeTransition(opacity: anim, child: child),
                      ),
                      child: activeCount > 0
                          ? Container(
                              key: ValueKey(activeCount),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: p.accentSoft,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '$activeCount active',
                                style: AppTextStyles.caption.copyWith(
                                  color: p.accent,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            )
                          : const SizedBox.shrink(key: ValueKey(0)),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      color: p.textPrimary,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: p.divider),
              // Scrollable filter groups
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSection(
                        title: context.l10n.location,
                        chips: _locations,
                        selectedValue: _location,
                        onChipSelected: (val) => _location = val,
                        moreSemanticsLabel: 'More locations',
                        onMoreTap: () => _openMorePicker(
                          title: 'Select Location',
                          subtitle: 'All 25 Cambodia provinces, Remote & custom',
                          icon: Icons.location_on_rounded,
                          catalog: FilterCatalog.allLocations,
                          targetChips: _locations,
                          selectedValue: _location,
                          hintText: 'Search province or type city...',
                          onSelected: (val) => _location = val,
                        ),
                      ),
                      const SizedBox(height: 18),
                      _buildSection(
                        title: context.l10n.jobCategory,
                        chips: _categories,
                        selectedValue: _category,
                        onChipSelected: (val) => _category = val,
                        moreSemanticsLabel: 'More job categories',
                        onMoreTap: () => _openMorePicker(
                          title: 'Select Category',
                          subtitle: 'Browse all job fields or add your own',
                          icon: Icons.work_outline_rounded,
                          catalog: FilterCatalog.allCategories,
                          targetChips: _categories,
                          selectedValue: _category,
                          hintText: 'Search category or type field...',
                          onSelected: (val) => _category = val,
                        ),
                      ),
                      const SizedBox(height: 18),
                      _buildSection(
                        title: context.l10n.experienceLevel,
                        chips: _levels,
                        selectedValue: _level,
                        onChipSelected: (val) => _level = val,
                        moreSemanticsLabel: 'More experience levels',
                        onMoreTap: () => _openMorePicker(
                          title: 'Select Experience Level',
                          subtitle: 'Pick seniority level or type custom',
                          icon: Icons.trending_up_rounded,
                          catalog: FilterCatalog.allLevels,
                          targetChips: _levels,
                          selectedValue: _level,
                          hintText: 'Search level or type custom...',
                          onSelected: (val) => _level = val,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Action Buttons
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: CustomButton(
                        text: context.l10n.reset,
                        isOutlined: true,
                        onPressed: _resetAll,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: CustomButton(
                        text: activeCount > 0
                            ? '${context.l10n.applyFilters} ($activeCount)'
                            : context.l10n.applyFilters,
                        onPressed: () {
                          HapticFeedback.lightImpact();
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterOptionChip extends StatefulWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _FilterOptionChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_FilterOptionChip> createState() => _FilterOptionChipState();
}

class _FilterOptionChipState extends State<_FilterOptionChip> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final selected = widget.isSelected;
    return AnimatedScale(
      scale: _pressed ? 0.96 : 1.0,
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? p.accent : p.surfaceElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? p.accent : p.border,
              width: 1.15,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                child: selected
                    ? const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              Text(
                widget.label,
                style: AppTextStyles.bodySmall.copyWith(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? Colors.white : p.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterMoreChip extends StatefulWidget {
  final VoidCallback onTap;

  const _FilterMoreChip({required this.onTap});

  @override
  State<_FilterMoreChip> createState() => _FilterMoreChipState();
}

class _FilterMoreChipState extends State<_FilterMoreChip> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedScale(
      scale: _pressed ? 0.95 : 1.0,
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
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: p.accentSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: p.accent.withValues(alpha: 0.35),
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.add_rounded,
                size: 16,
                color: p.accent,
              ),
              const SizedBox(width: 4),
              Text(
                context.l10n.more,
                style: AppTextStyles.bodySmall.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
