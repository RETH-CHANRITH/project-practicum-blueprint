import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/staggered_entrance.dart';

/// Discovery content displayed on the Search tab before typing:
/// recent searches, trending bilingual (EN/Khmer) job keywords, and browse-by-category cards.
class SearchExploreSection extends StatelessWidget {
  final List<String> recentSearches;
  final bool isKhmer;
  final ValueChanged<String> onSelectKeyword;
  final ValueChanged<String> onSelectCategory;
  final VoidCallback onClearRecent;

  const SearchExploreSection({
    super.key,
    required this.recentSearches,
    this.isKhmer = false,
    required this.onSelectKeyword,
    required this.onSelectCategory,
    required this.onClearRecent,
  });

  static const List<({String en, String kh, String query})> _popularKeywords = [
    (en: 'Flutter', kh: 'Flutter', query: 'Flutter'),
    (en: 'Backend', kh: 'Backend', query: 'Backend'),
    (en: 'UI/UX', kh: 'ឌីហ្សាញ UI/UX', query: 'UI/UX'),
    (en: 'Accounting', kh: 'គណនេយ្យ', query: 'Accounting'),
    (en: 'Marketing', kh: 'ទីផ្សារ', query: 'Marketing'),
    (en: 'Sales', kh: 'ផ្នែកលក់', query: 'Sales'),
    (en: 'Office Admin', kh: 'រដ្ឋបាល', query: 'Admin'),
    (en: 'Internship', kh: 'កម្មសិក្សា', query: 'Internship'),
  ];

  static const List<({String name, String khName, IconData icon})> _categories = [
    (name: 'Information Technology', khName: 'ព័ត៌មានវិទ្យា (IT)', icon: Icons.code_rounded),
    (name: 'Finance & Accounting', khName: 'ហិរញ្ញវត្ថុ និងគណនេយ្យ', icon: Icons.account_balance_outlined),
    (name: 'Marketing', khName: 'ទីផ្សារ និងផ្សព្វផ្សាយ', icon: Icons.campaign_outlined),
    (name: 'Sales', khName: 'ផ្នែកលក់', icon: Icons.trending_up_rounded),
    (name: 'Human Resources', khName: 'ធនធានមនុស្ស (HR)', icon: Icons.groups_outlined),
    (name: 'Education', khName: 'អប់រំ និងបង្រៀន', icon: Icons.school_outlined),
    (name: 'Banking', khName: 'ធនាគារ និងឥណទាន', icon: Icons.savings_outlined),
    (name: 'Hospitality & Tourism', khName: 'សណ្ឋាគារ និងទេសចរណ៍', icon: Icons.hotel_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 108),
      children: [
        if (recentSearches.isNotEmpty) ...[
          StaggeredEntrance(
            index: 0,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    isKhmer ? 'ការស្វែងរកថ្មីៗ' : 'Recent Searches',
                    style: AppTextStyles.h3.copyWith(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                InkWell(
                  onTap: onClearRecent,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Text(
                      isKhmer ? 'សម្អាត' : 'Clear',
                      style: AppTextStyles.caption.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          StaggeredEntrance(
            index: 1,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: recentSearches.map((term) {
                return PressScale(
                  onTap: () => onSelectKeyword(term),
                  pressedScale: 0.95,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE5ECF6)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.history_rounded,
                          size: 15,
                          color: AppColors.textMuted,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          term,
                          style: AppTextStyles.caption.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 24),
        ],
        StaggeredEntrance(
          index: 2,
          child: Text(
            isKhmer ? 'ការស្វែងរកពេញនិយម' : 'Popular Searches',
            style: AppTextStyles.h3.copyWith(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 10),
        StaggeredEntrance(
          index: 3,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _popularKeywords.map((item) {
              return PressScale(
                onTap: () => onSelectKeyword(isKhmer ? item.kh : item.query),
                pressedScale: 0.95,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    isKhmer ? item.kh : item.en,
                    style: AppTextStyles.caption.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 24),
        StaggeredEntrance(
          index: 4,
          child: Text(
            isKhmer ? 'រកមើលតាមផ្នែក' : 'Browse by Category',
            style: AppTextStyles.h3.copyWith(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _categories.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 2.15,
          ),
          itemBuilder: (context, index) {
            final cat = _categories[index];
            return StaggeredEntrance(
              index: index,
              child: PressScale(
                onTap: () => onSelectCategory(cat.name),
                pressedScale: 0.96,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE8EFF7)),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0F172A).withValues(alpha: 0.03),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          cat.icon,
                          size: 18,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          isKhmer ? cat.khName : cat.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.caption.copyWith(
                            fontSize: 12.2,
                            height: 1.25,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
