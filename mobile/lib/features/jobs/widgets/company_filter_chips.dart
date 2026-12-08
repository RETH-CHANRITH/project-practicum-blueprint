import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/company_model.dart';
import '../../../shared/widgets/press_scale.dart';

/// Dynamic horizontal company filter chips (All Companies, ABA Bank, etc.)
/// populated directly from real scraped companies in PostgreSQL.
class CompanyFilterChips extends StatelessWidget {
  final List<CompanyModel> companies;
  final CompanyModel? selectedCompany;
  final bool isLoading;
  final ValueChanged<CompanyModel?> onSelected;

  const CompanyFilterChips({
    super.key,
    required this.companies,
    required this.selectedCompany,
    required this.isLoading,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 42,
      child: isLoading && companies.isEmpty
          ? ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              itemCount: 5,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, _) => Container(
                width: 108,
                decoration: BoxDecoration(
                  color: p.surfaceSubtle,
                  borderRadius: BorderRadius.circular(21),
                ),
              ),
            )
          : ListView.separated(
              clipBehavior: Clip.none,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: companies.length + 1,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final isAll = index == 0;
                final company = isAll ? null : companies[index - 1];
                final isSelected = isAll
                    ? selectedCompany == null
                    : selectedCompany?.id == company?.id;
                final label = isAll ? context.l10n.allCompanies : company!.name;

                return PressScale(
                  onTap: () => onSelected(company),
                  pressedScale: 0.95,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSelected ? p.accent : p.surface,
                      borderRadius: BorderRadius.circular(21),
                      border: Border.all(
                        color: isSelected ? p.accent : p.border,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: p.accent.withValues(alpha: 0.22),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : [
                              BoxShadow(
                                color: p.shadowColor,
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                    ),
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 240),
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isSelected ? Colors.white : p.textSecondary,
                      ),
                      child: Text(label),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
