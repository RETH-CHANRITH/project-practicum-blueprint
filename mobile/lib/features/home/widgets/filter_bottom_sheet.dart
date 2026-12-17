import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/custom_button.dart';
import 'filter_option_picker_sheet.dart';

/// SCR-08: Filter Drawer / Sheet for granular job search filtering.
/// Opens as a smooth Right-to-Left slide-in drawer via [FilterBottomSheet.show].
class FilterBottomSheet extends StatefulWidget {
  final String? currentLocation;
  final String? currentCategory;
  final String? currentLevel;
  final bool isSideDrawer;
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
    this.isSideDrawer = false,
    required this.onApply,
  });

  /// Presents Filter Jobs as a dynamic Right-to-Left transforming side drawer
  /// with blurred dimmed backdrop and interactive swipe-right-to-close gesture.
  static Future<void> show(
    BuildContext context, {
    String? currentLocation,
    String? currentCategory,
    String? currentLevel,
    required void Function({
      String? location,
      String? category,
      String? level,
    }) onApply,
  }) {
    HapticFeedback.selectionClick();
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Filter Jobs',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 360),
      pageBuilder: (dialogContext, _, _) {
        final size = MediaQuery.of(dialogContext).size;
        final cardWidth = math.min(size.width - 32, 396.0);
        final maxCardHeight = size.height * 0.82;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Align(
              alignment: Alignment.center,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: cardWidth,
                  maxHeight: maxCardHeight,
                ),
                child: Material(
                  color: Colors.transparent,
                  child: _SwipeableRightDrawer(
                    drawerWidth: cardWidth,
                    child: FilterBottomSheet(
                      currentLocation: currentLocation,
                      currentCategory: currentCategory,
                      currentLevel: currentLevel,
                      isSideDrawer: true,
                      onApply: onApply,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: const Cubic(0.18, 1.0, 0.30, 1.0),
          reverseCurve: const Cubic(0.40, 0.0, 0.20, 1.0),
        );
        return AnimatedBuilder(
          animation: curved,
          child: RepaintBoundary(child: child),
          builder: (context, cachedChild) {
            final v = curved.value.clamp(0.0, 1.0);
            final screenWidth = MediaQuery.of(context).size.width;
            final drawerWidth = math.min(screenWidth * 0.86, 400.0);
            final dx = drawerWidth * (1.0 - v);
            final scale = 0.96 + (0.04 * v);

            return Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).maybePop(),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(
                        sigmaX: 4.5 * v,
                        sigmaY: 4.5 * v,
                      ),
                      child: Container(
                        color: const Color(0xFF0F172A)
                            .withValues(alpha: 0.44 * v),
                      ),
                    ),
                  ),
                ),
                Transform.translate(
                  offset: Offset(dx, 0),
                  child: Transform.scale(
                    scale: scale,
                    alignment: Alignment.centerRight,
                    child: Opacity(
                      opacity: (v * 1.35).clamp(0.0, 1.0),
                      child: cachedChild,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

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
    required IconData icon,
    required List<String> chips,
    required String selectedValue,
    required ValueChanged<String> onChipSelected,
    required VoidCallback onMoreTap,
    required String moreSemanticsLabel,
  }) {
    final p = context.palette;
    final isFiltered = selectedValue != 'All';
    final sectionBody = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: isFiltered
                    ? p.accent.withValues(alpha: p.isDark ? 0.24 : 0.14)
                    : p.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isFiltered
                      ? p.accent.withValues(alpha: 0.35)
                      : p.border,
                ),
              ),
              child: Icon(
                icon,
                size: 14,
                color: isFiltered ? p.accent : p.textSecondary,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: AppTextStyles.bodyMedium.copyWith(
                fontSize: 13.8,
                fontWeight: FontWeight.w700,
                color: p.textPrimary,
              ),
            ),
            const Spacer(),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: (widget.isSideDrawer && isFiltered)
                  ? Container(
                      key: ValueKey(selectedValue),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 5.5,
                            height: 5.5,
                            decoration: BoxDecoration(
                              color: p.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 110),
                            child: Text(
                              selectedValue,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: p.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(key: ValueKey('all')),
            ),
          ],
        ),
        const SizedBox(height: 10),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 7,
              runSpacing: 7,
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

    if (!widget.isSideDrawer) return sectionBody;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: p.background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isFiltered
              ? p.accent.withValues(alpha: 0.30)
              : p.border.withValues(alpha: 0.75),
        ),
      ),
      child: sectionBody,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final activeCount = _activeCount;
    final isDrawer = widget.isSideDrawer;
    final maxHeight = MediaQuery.of(context).size.height * 0.86;

    final content = Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: isDrawer
            ? BorderRadius.circular(28)
            : const BorderRadius.vertical(
                top: Radius.circular(AppConstants.radiusLarge),
              ),
        border: isDrawer
            ? Border.all(
                color: p.border.withValues(alpha: p.isDark ? 0.9 : 0.7),
                width: 1,
              )
            : null,
        boxShadow: isDrawer
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: p.isDark ? 0.50 : 0.20),
                  blurRadius: 30,
                  offset: const Offset(-6, 10),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: isDrawer
            ? BorderRadius.circular(28)
            : const BorderRadius.vertical(
                top: Radius.circular(AppConstants.radiusLarge),
              ),
        child: SafeArea(
          top: false,
          bottom: !isDrawer,
          left: false,
          right: false,
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isDrawer)
              // Drag handle (bottom sheet mode only)
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 4),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            // Header: Rich JobMatch gradient banner in floating card mode
            if (isDrawer)
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      p.accent,
                      Color.lerp(p.accent, const Color(0xFF0A3D91), 0.35)!,
                    ],
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      right: -24,
                      top: -28,
                      child: Container(
                        width: 110,
                        height: 110,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.10),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 56,
                      bottom: -36,
                      child: Container(
                        width: 74,
                        height: 74,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.07),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.28),
                              ),
                            ),
                            child: const Icon(
                              Icons.tune_rounded,
                              size: 20,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      context.l10n.filterJobs,
                                      style: AppTextStyles.h2.copyWith(
                                        color: Colors.white,
                                        fontSize: 18.5,
                                        fontWeight: FontWeight.w800,
                                      ),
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
                                                horizontal: 8,
                                                vertical: 2.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.white.withValues(alpha: 0.22),
                                                borderRadius: BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                '$activeCount active',
                                                style: AppTextStyles.caption.copyWith(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 11,
                                                ),
                                              ),
                                            )
                                          : const SizedBox.shrink(key: ValueKey(0)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  context.l10n.t(
                                    'Refine by location, category & level',
                                    'ចម្រោះតាមទីតាំង ប្រភេទ និងកម្រិតបទពិសោធន៍',
                                  ),
                                  style: AppTextStyles.caption.copyWith(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 11.8,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.pop(context),
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.16),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.25),
                                ),
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )
            else ...[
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
            ],
            // Scrollable filter groups
            Flexible(
              fit: FlexFit.loose,
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSection(
                      title: context.l10n.location,
                      icon: Icons.location_on_outlined,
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
                    const SizedBox(height: 12),
                    _buildSection(
                      title: context.l10n.jobCategory,
                      icon: Icons.work_outline_rounded,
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
                    const SizedBox(height: 12),
                    _buildSection(
                      title: context.l10n.experienceLevel,
                      icon: Icons.trending_up_rounded,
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
            if (isDrawer) Divider(height: 1, color: p.divider),
            // Action Buttons
            Padding(
              padding: EdgeInsets.fromLTRB(20, isDrawer ? 12 : 8, 20, 16),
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

    if (isDrawer) return content;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: content,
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

/// Wraps the right-docked filter drawer so users can smoothly drag/swipe right
/// to dismiss it naturally with spring-like snap-back if released early.
class _SwipeableRightDrawer extends StatefulWidget {
  final double drawerWidth;
  final Widget child;

  const _SwipeableRightDrawer({
    required this.drawerWidth,
    required this.child,
  });

  @override
  State<_SwipeableRightDrawer> createState() => _SwipeableRightDrawerState();
}

class _SwipeableRightDrawerState extends State<_SwipeableRightDrawer> {
  double _dragX = 0.0;
  bool _isDragging = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => setState(() => _isDragging = true),
      onHorizontalDragUpdate: (details) {
        final next = (_dragX + details.delta.dx).clamp(0.0, widget.drawerWidth);
        setState(() => _dragX = next);
      },
      onHorizontalDragEnd: (details) {
        final vx = details.primaryVelocity ?? 0.0;
        if (_dragX > widget.drawerWidth * 0.28 || vx > 420) {
          HapticFeedback.selectionClick();
          Navigator.of(context).maybePop();
        } else {
          setState(() {
            _isDragging = false;
            _dragX = 0.0;
          });
        }
      },
      onHorizontalDragCancel: () {
        setState(() {
          _isDragging = false;
          _dragX = 0.0;
        });
      },
      child: AnimatedContainer(
        duration: _isDragging
            ? Duration.zero
            : const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(_dragX, 0, 0),
        child: widget.child,
      ),
    );
  }
}
