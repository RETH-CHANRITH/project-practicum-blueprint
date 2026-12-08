import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';

/// Card styled identically to Required Skills showing skills the candidate is
/// missing for an AI-recommended job (only shown when opened from Recommendations).
class JobMissingSkillsCard extends StatelessWidget {
  final List<String> missingSkills;

  const JobMissingSkillsCard({
    super.key,
    required this.missingSkills,
  });

  @override
  Widget build(BuildContext context) {
    if (missingSkills.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    final redBg = p.isDark ? const Color(0xFF2E151B) : const Color(0xFFFEF2F2);
    final redFg = p.isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.border),
        boxShadow: [
          BoxShadow(
            color: p.shadowColor,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: redBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.cancel_outlined,
                  size: 18,
                  color: redFg,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                context.l10n.missingSkills,
                style: AppTextStyles.h3.copyWith(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: p.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: missingSkills.map((skill) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: redBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cancel_rounded,
                      size: 14,
                      color: redFg,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      skill,
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: redFg,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
