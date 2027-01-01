import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import 'setup_add_custom_sheet.dart';
import 'setup_section_card.dart';
import 'setup_selectable_chip.dart';
import 'setup_step_title.dart';

/// Step 4 of 4: Executive categorized AI skills selector with recessed search,
/// pinned selected skills tray, category pills, and solid skills card.
class SetupSkillsStep extends StatefulWidget {
  final List<String> availableSkills;
  final List<String> selectedSkills;
  final ValueChanged<String> onToggleSkill;
  final ValueChanged<String> onAddCustomSkill;

  const SetupSkillsStep({
    super.key,
    required this.availableSkills,
    required this.selectedSkills,
    required this.onToggleSkill,
    required this.onAddCustomSkill,
  });

  @override
  State<SetupSkillsStep> createState() => _SetupSkillsStepState();
}

class _SetupSkillsStepState extends State<SetupSkillsStep> {
  final _searchController = TextEditingController();
  String _query = '';
  String _activeCategory = 'Popular';

  static const List<String> _categories = [
    'All',
    'Popular',
    'Tech & IT',
    'Design',
    'Finance',
    'Marketing',
    'HR & Admin',
  ];

  static const Set<String> _popularSet = {
    'flutter',
    'dart',
    'python',
    'javascript',
    'ui/ux',
    'figma',
    'digital marketing',
    'accounting',
    'b2b sales',
    'customer service',
    'microsoft excel',
    'english communication',
    'khmer communication',
    'git',
  };

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  static String _categorizeSkill(String skill) {
    final s = skill.toLowerCase();
    if (s.contains('flutter') ||
        s.contains('dart') ||
        s.contains('python') ||
        s.contains('java') ||
        s.contains('fastapi') ||
        s.contains('api') ||
        s.contains('sql') ||
        s.contains('docker') ||
        s.contains('git') ||
        s.contains('firebase') ||
        s.contains('react') ||
        s.contains('cyber') ||
        s.contains('data') ||
        s.contains('it support')) {
      return 'Tech & IT';
    }
    if (s.contains('design') ||
        s.contains('figma') ||
        s.contains('adobe') ||
        s.contains('ui/ux')) {
      return 'Design';
    }
    if (s.contains('account') ||
        s.contains('audit') ||
        s.contains('financ') ||
        s.contains('quickbooks') ||
        s.contains('tax') ||
        s.contains('credit') ||
        s.contains('kyc') ||
        s.contains('loan') ||
        s.contains('risk') ||
        s.contains('teller')) {
      return 'Finance';
    }
    if (s.contains('market') ||
        s.contains('seo') ||
        s.contains('brand') ||
        s.contains('copy') ||
        s.contains('social media') ||
        s.contains('sales') ||
        s.contains('crm') ||
        s.contains('lead') ||
        s.contains('business dev') ||
        s.contains('negotiat')) {
      return 'Marketing';
    }
    return 'HR & Admin';
  }

  Future<void> _openAddSkillCard() async {
    final added = await showSetupAddSheet(
      context,
      title: 'Add Custom Skill',
      subtitle: 'Add any tool, language, or trade skill for AI matching.',
      hintText: 'e.g. Seller, Cashier, React',
      icon: Icons.auto_awesome_outlined,
    );
    if (added != null && added.isNotEmpty) {
      widget.onAddCustomSkill(added);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final surface = isDark ? const Color(0xFF111C2E) : Colors.white;
    final border = isDark ? const Color(0xFF223047) : const Color(0xFFE6EDF6);
    final textPrimary = isDark
        ? const Color(0xFFF1F5F9)
        : const Color(0xFF0F172A);
    final textSecondary = isDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);
    final hintColor = isDark
        ? const Color(0xFF64748B)
        : const Color(0xFF94A3B8);

    final trimmed = _query.trim();
    final lowerQuery = trimmed.toLowerCase();

    final allSkills = <String>{
      ...widget.selectedSkills,
      ...widget.availableSkills,
    }.toList();

    final List<String> displayedSkills;
    if (lowerQuery.isNotEmpty) {
      displayedSkills = allSkills
          .where((s) => s.toLowerCase().contains(lowerQuery))
          .toList();
    } else if (_activeCategory == 'All') {
      displayedSkills = allSkills;
    } else if (_activeCategory == 'Popular') {
      final popular = allSkills
          .where((s) => _popularSet.contains(s.toLowerCase()))
          .toList();
      displayedSkills = popular.isNotEmpty
          ? popular
          : allSkills.take(12).toList();
    } else {
      displayedSkills = allSkills
          .where((s) => _categorizeSkill(s) == _activeCategory)
          .toList();
    }

    final exactMatchExists = allSkills.any(
      (s) => s.toLowerCase() == lowerQuery,
    );
    final hasSelected = widget.selectedSkills.isNotEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 114),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SetupStepTitle(
            icon: Icons.auto_awesome_rounded,
            eyebrow: 'AI Matching',
            title: 'Your top skills for',
            accent: 'AI Matching',
            subtitle: 'Pick at least 1 skill to unlock live Match % scores.',
            trailing: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              decoration: BoxDecoration(
                color: hasSelected
                    ? const Color(0xFF10B981)
                          .withValues(alpha: isDark ? 0.22 : 0.12)
                    : surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: hasSelected
                      ? const Color(0xFF10B981).withValues(alpha: 0.45)
                      : border,
                ),
              ),
              child: Text(
                '${widget.selectedSkills.length} selected',
                style: AppTextStyles.caption.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: hasSelected
                      ? (isDark
                            ? const Color(0xFF34D399)
                            : AppColors.secondaryDark)
                      : textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _query = v),
            style: AppTextStyles.body.copyWith(
              fontSize: 14.5,
              color: textPrimary,
            ),
            decoration: InputDecoration(
              hintText: 'Search skills (e.g. Flutter, Excel)...',
              hintStyle: AppTextStyles.body.copyWith(
                fontSize: 14,
                color: hintColor,
              ),
              prefixIcon: Icon(
                Icons.search_rounded,
                color: hintColor,
                size: 20,
              ),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: Icon(
                        Icons.clear_rounded,
                        size: 18,
                        color: textSecondary,
                      ),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: surface,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 13.5,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: accent, width: 1.6),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topLeft,
            child: hasSelected
                ? Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981)
                          .withValues(alpha: isDark ? 0.14 : 0.08),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFF10B981)
                            .withValues(alpha: isDark ? 0.34 : 0.28),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              size: 15,
                              color: isDark
                                  ? const Color(0xFF34D399)
                                  : AppColors.secondaryDark,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Selected Skills',
                              style: AppTextStyles.caption.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? const Color(0xFF34D399)
                                    : AppColors.secondaryDark,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: widget.selectedSkills.map((skill) {
                            return InkWell(
                              onTap: () => widget.onToggleSkill(skill),
                              borderRadius: BorderRadius.circular(11),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: surface,
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: const Color(0xFF10B981)
                                        .withValues(alpha: 0.42),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      skill,
                                      style: AppTextStyles.caption.copyWith(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? const Color(0xFF6EE7B7)
                                            : AppColors.secondaryDark,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Icon(
                                      Icons.close_rounded,
                                      size: 14,
                                      color: isDark
                                          ? const Color(0xFF6EE7B7)
                                          : AppColors.secondaryDark,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          if (lowerQuery.isEmpty) ...[
            const SizedBox(height: 14),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _categories.length,
                separatorBuilder: (context, index) => const SizedBox(width: 7),
                itemBuilder: (context, idx) {
                  final cat = _categories[idx];
                  final isActive = _activeCategory == cat;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _activeCategory = cat);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: isActive ? textPrimary : surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isActive ? textPrimary : border,
                        ),
                      ),
                      child: Text(
                        cat,
                        style: AppTextStyles.caption.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: isActive
                              ? (isDark
                                    ? const Color(0xFF0A111E)
                                    : Colors.white)
                              : textSecondary,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 14),
          SetupSectionCard(
            title: lowerQuery.isNotEmpty
                ? 'Search Results'
                : '$_activeCategory Skills',
            badgeText: '${displayedSkills.length} options',
            badgeHighlighted: false,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Align(
                key: ValueKey('$_activeCategory|$lowerQuery'),
                alignment: Alignment.topLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...displayedSkills.map((skill) {
                      final isSelected = widget.selectedSkills.contains(skill);
                      return SetupSelectableChip(
                        label: skill,
                        icon: isSelected ? Icons.check_rounded : null,
                        selected: isSelected,
                        compact: true,
                        onTap: () => widget.onToggleSkill(skill),
                      );
                    }),
                    if (trimmed.isNotEmpty && !exactMatchExists)
                      SetupAddChip(
                        label: "Add '$trimmed'",
                        onTap: () {
                          widget.onAddCustomSkill(trimmed);
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
                    SetupAddChip(label: 'Add Skill', onTap: _openAddSkillCard),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
