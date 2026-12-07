import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../data/models/company_model.dart';
import '../../../shared/widgets/company_avatar.dart';
import '../../../shared/widgets/press_scale.dart';

/// Clean single-card Company overview displayed directly inside JobDetailScreen
/// using live data from `GET /api/v1/companies/{id}` (no extra screen needed).
class JobCompanyCard extends StatelessWidget {
  final String companyName;
  final String? logoUrl;
  final String? fallbackWebsiteUrl;
  final CompanyModel? company;

  const JobCompanyCard({
    super.key,
    required this.companyName,
    this.logoUrl,
    this.fallbackWebsiteUrl,
    this.company,
  });

  Future<void> _openWebsite(BuildContext context, String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return;
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open company website.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = company?.name ?? companyName;
    final resolvedLogo = company?.logoUrl ?? logoUrl;
    final website = (company?.websiteUrl != null && company!.websiteUrl!.trim().isNotEmpty)
        ? company!.websiteUrl!.trim()
        : (fallbackWebsiteUrl != null && fallbackWebsiteUrl!.trim().isNotEmpty)
            ? fallbackWebsiteUrl!.trim()
            : null;
    final headquarters = company?.headquarters ?? 'Phnom Penh';
    final industry = company?.industry;
    final description = company?.description;
    final openJobs = company?.activeJobsCount;
    final isVerified = company?.isVerified ?? false;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8EFF7)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.03),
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
                  color: const Color(0xFFEEF5FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.business_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'About Company',
                  style: AppTextStyles.h3.copyWith(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (website != null)
                PressScale(
                  onTap: () => _openWebsite(context, website),
                  pressedScale: 0.94,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF5FF),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Website',
                          style: AppTextStyles.caption.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.north_east_rounded,
                          size: 13,
                          color: AppColors.primary,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              CompanyAvatar(company: name, logoUrl: resolvedLogo, size: 46),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodyMedium.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (isVerified) ...[
                          const SizedBox(width: 5),
                          const Icon(
                            Icons.verified_rounded,
                            size: 16,
                            color: AppColors.primary,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      (industry != null && industry.trim().isNotEmpty)
                          ? industry.trim()
                          : (isVerified ? 'Verified Employer' : 'Employer in Cambodia'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 12.5,
                        color: isVerified
                            ? AppColors.primary
                            : AppColors.textSecondary,
                        fontWeight:
                            isVerified ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _CompanyMetaPill(
                icon: Icons.location_city_rounded,
                label: 'HQ: $headquarters',
              ),
              if (openJobs != null && openJobs > 0)
                _CompanyMetaPill(
                  icon: Icons.work_outline_rounded,
                  label: '$openJobs ${openJobs == 1 ? 'Open Job' : 'Open Jobs'}',
                ),
            ],
          ),
          if (description != null && description.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              description.trim(),
              style: AppTextStyles.body.copyWith(
                fontSize: 13.8,
                height: 1.55,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CompanyMetaPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _CompanyMetaPill({
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: AppColors.textSecondary),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
