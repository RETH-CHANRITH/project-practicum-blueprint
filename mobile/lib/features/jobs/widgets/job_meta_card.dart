import 'package:flutter/material.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../data/models/job_model.dart';

/// Card showing structured vacancy metadata (Salary, Experience, Source platform).
class JobMetaCard extends StatelessWidget {
  final JobModel job;

  const JobMetaCard({super.key, required this.job});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppConstants.radiusMedium),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _MetaItem(
            label: 'Salary',
            value: job.formattedSalary,
            icon: Icons.attach_money,
          ),
          _MetaItem(
            label: 'Experience',
            value: job.experienceLevel,
            icon: Icons.work_outline,
          ),
          _MetaItem(
            label: 'Source',
            value: job.source,
            icon: Icons.public,
          ),
        ],
      ),
    );
  }
}

class _MetaItem extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _MetaItem({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(height: 4),
        Text(value, style: AppTextStyles.bodyMedium),
        Text(label, style: AppTextStyles.caption),
      ],
    );
  }
}
