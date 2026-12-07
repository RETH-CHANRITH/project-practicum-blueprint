import 'package:flutter/material.dart';
import 'setup_step_title.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import 'setup_add_custom_sheet.dart';
import 'setup_selectable_chip.dart';

/// Step 4 of 4: Clean categorized AI skills selector with search,
/// pinned selected skills tray, category tabs, and floating `+ Add Skill` card.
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
      displayedSkills =
          popular.isNotEmpty ? popular : allSkills.take(12).toList();
    } else {
      displayedSkills = allSkills
          .where((s) => _categorizeSkill(s) == _activeCategory)
          .toList();
    }

    final exactMatchExists =
        allSkills.any((s) => s.toLowerCase() == lowerQuery);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 100),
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
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: widget.selectedSkills.isNotEmpty
                    ? AppColors.secondaryLight
                    : AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: widget.selectedSkills.isNotEmpty
                      ? AppColors.secondary.withValues(alpha: 0.4)
                      : const Color(0xFFE5ECF6),
                ),
              ),
              child: Text(
                '${widget.selectedSkills.length} selected',
                style: AppTextStyles.caption.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: widget.selectedSkills.isNotEmpty
                      ? AppColors.secondaryDark
                      : AppColors.textMuted,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _query = v),
            style: AppTextStyles.body.copyWith(fontSize: 14.5),
            decoration: InputDecoration(
              hintText: 'Search skills (e.g. Flutter, Excel)...',
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: AppColors.textMuted,
                size: 20,
              ),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(
                        Icons.clear_rounded,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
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
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topLeft,
            child: widget.selectedSkills.isNotEmpty
                ? Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 14),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.secondaryLight.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.secondary.withValues(alpha: 0.30),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Selected Skills',
                          style: AppTextStyles.caption.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.secondaryDark,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: widget.selectedSkills.map((skill) {
                            return InkWell(
                              onTap: () => widget.onToggleSkill(skill),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppColors.secondary
                                        .withValues(alpha: 0.45),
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
                                        color: AppColors.secondaryDark,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    const Icon(
                                      Icons.close_rounded,
                                      size: 14,
                                      color: AppColors.secondaryDark,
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
            const SizedBox(height: 16),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _categories.length,
                separatorBuilder: (context, index) => const SizedBox(width: 8),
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
                        color: isActive ? AppColors.textPrimary : AppColors.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isActive
                              ? AppColors.textPrimary
                              : const Color(0xFFE5ECF6),
                        ),
                      ),
                      child: Text(
                        cat,
                        style: AppTextStyles.caption.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color:
                              isActive ? Colors.white : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE5ECF6)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.025),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      lowerQuery.isNotEmpty
                          ? 'Search Results'
                          : '$_activeCategory Skills',
                      style: AppTextStyles.bodySmall.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${displayedSkills.length} options',
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Align(
                    key: ValueKey('$_activeCategory|$lowerQuery'),
                    alignment: Alignment.topLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ...displayedSkills.map((skill) {
                          final isSelected =
                              widget.selectedSkills.contains(skill);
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
                        SetupAddChip(
                          label: 'Add Skill',
                          onTap: _openAddSkillCard,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
