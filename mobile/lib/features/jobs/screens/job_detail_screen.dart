import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/job_formatters.dart';
import '../../../core/utils/time_ago.dart';
import '../../../data/models/company_model.dart';
import '../../../data/models/job_model.dart';
import '../../../data/repositories/companies_repository.dart';
import '../../../shared/widgets/company_avatar.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/staggered_entrance.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../../home/providers/jobs_provider.dart';
import '../utils/job_description_parser.dart';
import '../widgets/floating_apply_bar.dart';
import '../widgets/source_credit_label.dart';
import '../widgets/job_company_card.dart';
import '../widgets/job_contact_card.dart';
import '../widgets/job_description_card.dart';
import '../widgets/job_location_map_card.dart';
import '../widgets/job_meta_card.dart';

/// SCR-04: Job Detail Screen with instant transition, formatted metadata card,
/// smooth description cross-fade, and centered floating `Apply Now` CTA.
class JobDetailScreen extends StatefulWidget {
  final JobModel job;

  const JobDetailScreen({super.key, required this.job});

  @override
  State<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends State<JobDetailScreen> {
  final _companiesRepository = CompaniesRepository();
  JobModel? _fullJob;
  CompanyModel? _company;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _fullJob = widget.job;
    _fetchFullDetails();
  }

  Future<void> _fetchFullDetails() async {
    setState(() => _isLoading = true);
    final detail =
        await context.read<JobsProvider>().getJobDetail(widget.job.id);
    if (!mounted) return;
    final resolvedJob = detail ?? widget.job;
    setState(() {
      if (detail != null) {
        _fullJob = detail;
      }
      _isLoading = false;
    });

    final companyId = resolvedJob.companyId;
    if (companyId != null) {
      try {
        final comp = await _companiesRepository.getCompany(companyId);
        if (mounted) {
          setState(() => _company = comp);
        }
      } catch (_) {
        // Keep graceful fallback using job.company & job.companyLogoUrl
      }
    }
  }

  Future<void> _launchApplyUrl() async {
    final urlString = _fullJob?.applicationUrl ??
        _fullJob?.sourceUrl ??
        widget.job.sourceUrl;
    if (urlString.isEmpty) return;

    final uri = Uri.parse(urlString);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open external job link.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = _fullJob ?? widget.job;
    final bookmarks = context.watch<BookmarksProvider>();
    final isSaved = bookmarks.isBookmarked(job.id);
    final category = cleanJobCategory(job.jobCategory);
    final parsed = JobDescriptionParser.parse(
      rawDescription: job.description,
      fallbackLocation: job.normalizedLocation ?? job.location,
      knownDeadline: job.deadline,
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                _DetailTopBar(
                  isSaved: isSaved,
                  onBack: () => Navigator.of(context).maybePop(),
                  onToggleSave: () => bookmarks.toggleBookmark(job),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 130),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Card 1: Company, Title & Category Header
                        StaggeredEntrance(
                          index: 0,
                          child: _JobHeaderBlock(
                            job: job,
                            category: category,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Card 2: Salary, Job Type, Experience & Work Mode
                        StaggeredEntrance(
                          index: 1,
                          child: JobMetaCard(job: job),
                        ),

                        // Card 3: Required Skills (when available)
                        if (job.skills.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          StaggeredEntrance(
                            index: 2,
                            child: _SkillsCard(skills: job.skills),
                          ),
                        ],

                        // Card 4: Clean Job Description
                        const SizedBox(height: 16),
                        StaggeredEntrance(
                          index: 3,
                          child: JobDescriptionCard(
                            paragraphs: parsed.paragraphs,
                            isLoading: _isLoading,
                          ),
                        ),

                        // Card 5: Location & Interactive Google Maps Card
                        const SizedBox(height: 16),
                        StaggeredEntrance(
                          index: 4,
                          child: JobLocationMapCard(
                            address: parsed.address,
                            companyName: job.company,
                          ),
                        ),

                        // Card 6: Application & Contact Info (uses DB columns first, then parsed fallback)
                        const SizedBox(height: 16),
                        StaggeredEntrance(
                          index: 5,
                          child: JobContactCard(
                            deadline: job.deadline ?? parsed.deadline,
                            schedule: parsed.schedule,
                            email: job.applyEmail ?? parsed.email,
                            phone: job.applyPhone ?? parsed.phone,
                            telegram: job.applyTelegram ?? parsed.telegram,
                            companyUrl: job.companyUrl,
                            applicationUrl: job.applicationUrl,
                            sourceUrl: job.sourceUrl,
                            sourceName: job.source,
                          ),
                        ),

                        // Card 7: About Company Card (live from `companies` table, right inside this screen)
                        const SizedBox(height: 16),
                        StaggeredEntrance(
                          index: 6,
                          child: JobCompanyCard(
                            companyName: job.company,
                            logoUrl: job.companyLogoUrl,
                            fallbackWebsiteUrl: job.companyUrl,
                            company: _company,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: FloatingApplyBar(onApply: _launchApplyUrl),
          ),
        ],
      ),
    );
  }
}

class _DetailTopBar extends StatelessWidget {
  final bool isSaved;
  final VoidCallback onBack;
  final VoidCallback onToggleSave;

  const _DetailTopBar({
    required this.isSaved,
    required this.onBack,
    required this.onToggleSave,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
      child: Row(
        children: [
          PressScale(
            onTap: onBack,
            pressedScale: 0.92,
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFE5ECF6)),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                'Job Details',
                style: AppTextStyles.h3.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          PressScale(
            onTap: onToggleSave,
            pressedScale: 0.90,
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: isSaved ? AppColors.primaryLight : AppColors.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSaved
                      ? AppColors.primary.withValues(alpha: 0.35)
                      : const Color(0xFFE5ECF6),
                ),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                switchInCurve: Curves.easeOutBack,
                transitionBuilder: (child, anim) =>
                    ScaleTransition(scale: anim, child: child),
                child: Icon(
                  isSaved
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  key: ValueKey(isSaved),
                  size: 20,
                  color: isSaved ? AppColors.primary : AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _JobHeaderBlock extends StatelessWidget {
  final JobModel job;
  final String? category;

  const _JobHeaderBlock({
    required this.job,
    required this.category,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE8EFF7)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CompanyAvatar(
                company: job.company,
                logoUrl: job.companyLogoUrl,
                size: 54,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.company,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    SourceCreditLabel(
                      source: job.source,
                      sourceUrl: job.sourceUrl,
                      postedTimeAgo: timeAgo(job.postedAt ?? job.createdAt),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            job.title,
            style: AppTextStyles.h1.copyWith(
              fontSize: 22,
              height: 1.24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _HeaderPill(
                icon: Icons.location_on_rounded,
                label: job.normalizedLocation ?? job.location,
                iconColor: AppColors.primary,
              ),
              if (category != null)
                _HeaderPill(
                  icon: Icons.category_outlined,
                  label: category!,
                ),
              if (job.jobSubcategory != null &&
                  job.jobSubcategory!.trim().isNotEmpty &&
                  job.jobSubcategory!.toLowerCase() != 'unknown' &&
                  job.jobSubcategory != category)
                _HeaderPill(
                  icon: Icons.layers_outlined,
                  label: job.jobSubcategory!,
                ),
              _HeaderPill(
                icon: Icons.verified_outlined,
                label: job.status == 'active' ? 'Active' : job.status,
                iconColor: const Color(0xFF059669),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? iconColor;

  const _HeaderPill({
    required this.icon,
    required this.label,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: iconColor ?? AppColors.textSecondary),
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

class _SkillsCard extends StatelessWidget {
  final List<String> skills;

  const _SkillsCard({required this.skills});

  @override
  Widget build(BuildContext context) {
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
                  Icons.auto_awesome_outlined,
                  size: 18,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Required Skills',
                style: AppTextStyles.h3.copyWith(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: skills.map((skill) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF5FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  skill,
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
