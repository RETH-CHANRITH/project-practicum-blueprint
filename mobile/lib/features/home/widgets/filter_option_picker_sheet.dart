import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';

/// Curated default chips and full Cambodia / JobMatch catalogs for Filter Jobs.
class FilterCatalog {
  FilterCatalog._();

  static const List<String> defaultLocations = [
    'All',
    'Phnom Penh',
    'Siem Reap',
    'Battambang',
    'Sihanoukville',
    'Remote',
  ];

  static const List<String> allLocations = [
    'Phnom Penh',
    'Siem Reap',
    'Battambang',
    'Sihanoukville',
    'Kandal',
    'Kampong Speu',
    'Kampong Cham',
    'Kampong Thom',
    'Kampot',
    'Takeo',
    'Banteay Meanchey',
    'Svay Rieng',
    'Prey Veng',
    'Pursat',
    'Koh Kong',
    'Kratie',
    'Preah Vihear',
    'Mondulkiri',
    'Ratanakiri',
    'Stung Treng',
    'Kep',
    'Pailin',
    'Oddar Meanchey',
    'Kampong Chhnang',
    'Tbong Khmum',
    'Remote',
    'Hybrid',
  ];

  static const List<String> defaultCategories = [
    'All',
    'Information Technology',
    'Finance & Accounting',
    'Marketing',
    'Sales',
    'Administration',
    'Human Resources',
    'Education',
  ];

  static const List<String> allCategories = [
    'Information Technology',
    'Finance & Accounting',
    'Marketing',
    'Sales',
    'Administration',
    'Human Resources',
    'Education',
    'Banking',
    'Engineering',
    'Hospitality & Tourism',
    'Logistics & Supply Chain',
    'Legal & Compliance',
    'Healthcare',
    'Customer Service',
    'Operations & Security',
    'Design & Creative',
    'NGO & Non-Profit',
    'Construction & Real Estate',
    'Media & Communications',
  ];

  static const List<String> defaultLevels = [
    'All',
    'Internship',
    'Entry-level',
    'Junior',
    'Mid-level',
    'Senior',
  ];

  static const List<String> allLevels = [
    'Internship',
    'Entry-level',
    'Junior',
    'Mid-level',
    'Senior',
    'Lead',
    'Manager',
    'Director',
    'Executive',
  ];
}

/// Opens a smooth searchable modal picker for extra filter options or custom input.
Future<String?> showFilterOptionPicker(
  BuildContext context, {
  required String title,
  required String subtitle,
  required IconData icon,
  required List<String> options,
  required String selectedValue,
  required String hintText,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 300),
      reverseDuration: Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ),
    builder: (ctx) => _FilterOptionPickerSheet(
      title: title,
      subtitle: subtitle,
      icon: icon,
      options: options,
      selectedValue: selectedValue,
      hintText: hintText,
    ),
  );
}

class _FilterOptionPickerSheet extends StatefulWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final List<String> options;
  final String selectedValue;
  final String hintText;

  const _FilterOptionPickerSheet({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.options,
    required this.selectedValue,
    required this.hintText,
  });

  @override
  State<_FilterOptionPickerSheet> createState() =>
      _FilterOptionPickerSheetState();
}

class _FilterOptionPickerSheetState extends State<_FilterOptionPickerSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _pick(String value) {
    HapticFeedback.selectionClick();
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final trimmed = _query.trim();
    final lowerQuery = trimmed.toLowerCase();

    final filtered = trimmed.isEmpty
        ? widget.options
        : widget.options
            .where((opt) => opt.toLowerCase().contains(lowerQuery))
            .toList();

    final hasExactMatch = trimmed.isEmpty ||
        widget.options.any((opt) => opt.toLowerCase() == lowerQuery);

    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final maxHeight = MediaQuery.of(context).size.height * 0.72;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Drag handle
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 8),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: p.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 12, 12),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          widget.icon,
                          size: 20,
                          color: p.accent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: AppTextStyles.h3.copyWith(
                                color: p.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.subtitle,
                              style: AppTextStyles.caption.copyWith(
                                color: p.textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        color: p.textSecondary,
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
                // Search field
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(() => _query = value),
                    textInputAction: TextInputAction.search,
                    style: AppTextStyles.body.copyWith(color: p.textPrimary),
                    decoration: InputDecoration(
                      hintText: widget.hintText,
                      hintStyle: AppTextStyles.bodySmall.copyWith(
                        color: p.textMuted,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: p.textSecondary,
                      ),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              color: p.textMuted,
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: p.surfaceElevated,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: p.accent,
                          width: 1.4,
                        ),
                      ),
                    ),
                  ),
                ),
                // Custom add banner when user types an option not in catalog
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  child: !hasExactMatch
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                          child: _CustomAddBanner(
                            label: trimmed,
                            onTap: () => _pick(trimmed),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                const SizedBox(height: 12),
                // Options list
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 2, 20, 20),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: filtered.isEmpty
                          ? Padding(
                              key: const ValueKey('empty'),
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              child: Center(
                                child: Text(
                                  'No matching option in list — tap above to use "$trimmed"',
                                  style: AppTextStyles.bodySmall.copyWith(
                                    color: p.textSecondary,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            )
                          : SizedBox(
                              key: ValueKey('wrap-${filtered.length}-$lowerQuery'),
                              width: double.infinity,
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: filtered.map((option) {
                                  final isSelected =
                                      option.toLowerCase() ==
                                      widget.selectedValue.toLowerCase();
                                  return _PickerOptionPill(
                                    label: option,
                                    isSelected: isSelected,
                                    onTap: () => _pick(option),
                                  );
                                }).toList(),
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomAddBanner extends StatefulWidget {
  final String label;
  final VoidCallback onTap;

  const _CustomAddBanner({
    required this.label,
    required this.onTap,
  });

  @override
  State<_CustomAddBanner> createState() => _CustomAddBannerState();
}

class _CustomAddBannerState extends State<_CustomAddBanner> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedScale(
      scale: _pressed ? 0.98 : 1.0,
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: p.accentSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: p.accent.withValues(alpha: 0.35),
              width: 1.2,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.add_rounded,
                  size: 16,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Use "${widget.label}"',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.accent,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(
                Icons.arrow_forward_rounded,
                size: 16,
                color: p.accent,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickerOptionPill extends StatefulWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _PickerOptionPill({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_PickerOptionPill> createState() => _PickerOptionPillState();
}

class _PickerOptionPillState extends State<_PickerOptionPill> {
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? p.accent : p.surfaceElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? p.accent : p.border,
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(
                  Icons.check_rounded,
                  size: 15,
                  color: Colors.white,
                ),
                const SizedBox(width: 6),
              ],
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
