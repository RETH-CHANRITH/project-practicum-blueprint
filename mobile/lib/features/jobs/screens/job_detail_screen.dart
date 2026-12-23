import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../core/utils/job_formatters.dart';
import '../../../core/utils/time_ago.dart';
import '../../../data/models/company_model.dart';
import '../../../data/models/job_model.dart';
import '../../../data/repositories/companies_repository.dart';
import '../../../shared/widgets/company_avatar.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/season_atmosphere_overlay.dart';
import '../../../shared/widgets/source_badge_pill.dart';
import '../../../shared/widgets/staggered_entrance.dart';
import '../../auth/providers/auth_provider.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../../notifications/providers/notifications_provider.dart';
import '../../profile/providers/apply_history_provider.dart';
import '../../profile/providers/preferences_provider.dart';
import '../../home/providers/jobs_provider.dart';
import '../utils/job_description_parser.dart';
import '../widgets/floating_apply_bar.dart';
import '../widgets/source_credit_label.dart';
import '../widgets/job_company_card.dart';
import '../widgets/job_contact_card.dart';
import '../widgets/job_description_card.dart';
import '../widgets/job_location_map_card.dart';
import '../widgets/job_meta_card.dart';
import '../widgets/job_missing_skills_card.dart';

/// Optional route arguments when opening JobDetailScreen from AI Recommendations
/// so Missing Skills are displayed exclusively for recommendation flows.
class JobDetailArgs {
  final JobModel job;
  final List<String> missingSkills;

  const JobDetailArgs({
    required this.job,
    this.missingSkills = const [],
  });
}

/// SCR-04: Job Detail Screen with instant transition, formatted metadata card,
/// smooth description cross-fade, and centered floating `Apply Now` CTA.
class JobDetailScreen extends StatefulWidget {
  final JobModel job;
  final List<String> missingSkills;

  const JobDetailScreen({
    super.key,
    required this.job,
    this.missingSkills = const [],
  });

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
    final job = _fullJob ?? widget.job;
    final urlString = _fullJob?.applicationUrl ??
        _fullJob?.sourceUrl ??
        widget.job.sourceUrl;
    if (urlString.isEmpty) return;

    // Record application with exact date, year, and time in Apply History,
    // and fire a real-time confirmation notification with company & role.
    try {
      final userId = context.read<AuthProvider>().currentUser?.id;
      context.read<ApplyHistoryProvider>().recordApplication(
            job,
            userId: userId,
          );
      final prefs = context.read<PreferencesProvider>();
      context.read<NotificationsProvider>().notifyApplicationSubmitted(
            job,
            notificationsEnabled: prefs.jobNotificationsEnabled,
            isKhmer: prefs.isKhmer,
            userId: userId,
          );
    } catch (_) {
      // Safe no-op in isolated widget tests without providers.
    }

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

    final p = context.palette;
    return Scaffold(
      backgroundColor: p.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const SeasonAtmosphereBackdrop(),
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

                        // Card 3b: Missing Skills (only shown when opened from AI Recommendations)
                        if (widget.missingSkills.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          StaggeredEntrance(
                            index: 3,
                            child: JobMissingSkillsCard(
                              missingSkills: widget.missingSkills,
                            ),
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
    final p = context.palette;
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
                color: p.surface,
                shape: BoxShape.circle,
                border: Border.all(color: p.border),
              ),
              child: Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: p.textPrimary,
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                context.l10n.jobDetails,
                style: AppTextStyles.h3.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: p.textPrimary,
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
                color: isSaved
                    ? p.accent.withValues(alpha: p.isDark ? 0.22 : 0.12)
                    : p.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSaved
                      ? p.accent.withValues(alpha: 0.40)
                      : p.border,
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
                  color: isSaved ? p.accent : p.textPrimary,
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
    final p = context.palette;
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
                        color: p.textPrimary,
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
              color: p.textPrimary,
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
                iconColor: p.accent,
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
                label: job.status == 'active'
                    ? context.l10n.active
                    : job.status,
                iconColor: const Color(0xFF059669),
              ),
              SourceBadgePill(
                source: job.source,
                sourceUrl: job.sourceUrl,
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
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: p.chipBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: iconColor ?? p.textSecondary),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: p.textPrimary,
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
    final p = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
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
                  color: p.accent.withValues(alpha: p.isDark ? 0.18 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.auto_awesome_outlined,
                  size: 18,
                  color: p.accent,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                context.l10n.requiredSkills,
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
            children: skills.map((skill) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: p.isDark ? 0.18 : 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  skill,
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: p.accent,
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
