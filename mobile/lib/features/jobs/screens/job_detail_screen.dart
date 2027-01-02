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
import '../../../shared/widgets/floating_glass_top_bar.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/season_atmosphere_overlay.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';
import '../../../shared/widgets/source_badge_pill.dart';
import '../../../shared/widgets/staggered_entrance.dart';
import '../../auth/providers/auth_provider.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../../notifications/providers/notifications_provider.dart';
import '../../profile/providers/apply_history_provider.dart';
import '../../profile/providers/preferences_provider.dart';
import '../../home/providers/jobs_provider.dart';
import '../utils/job_description_parser.dart';
import '../widgets/apply_confirmation_dialog.dart';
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
  final Future<bool> Function(Uri uri)? externalUrlLauncher;

  const JobDetailScreen({
    super.key,
    required this.job,
    this.missingSkills = const [],
    this.externalUrlLauncher,
  });

  @override
  State<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends State<JobDetailScreen>
    with WidgetsBindingObserver {
  final _companiesRepository = CompaniesRepository();
  final _scrollController = ScrollController();
  JobModel? _fullJob;
  CompanyModel? _company;
  bool _isLoading = false;
  JobModel? _pendingApplyJob;
  int? _pendingApplyUserId;
  bool _didLeaveAppForApply = false;
  bool _isConfirmDialogOpen = false;
  String? _cachedParseKey;
  ParsedJobDetails? _cachedParsed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fullJob = widget.job;
    _fetchFullDetails();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_pendingApplyJob == null) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _didLeaveAppForApply = true;
      return;
    }
    if (state == AppLifecycleState.resumed &&
        _didLeaveAppForApply &&
        !_isConfirmDialogOpen) {
      final jobToConfirm = _pendingApplyJob!;
      final expectedUserId = _pendingApplyUserId;
      _pendingApplyJob = null;
      _pendingApplyUserId = null;
      _didLeaveAppForApply = false;
      Future<void>.delayed(const Duration(milliseconds: 220), () {
        if (!mounted || _isConfirmDialogOpen) return;
        _promptApplyConfirmation(jobToConfirm, expectedUserId: expectedUserId);
      });
    }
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

    // Only prompt "Did you apply?" upon returning to the app if the user has
    // not already confirmed applying to this job — avoids false alerts when
    // someone merely opens the external posting to view details.
    var alreadyApplied = false;
    int? activeUserId;
    try {
      activeUserId = context.read<AuthProvider>().currentUser?.id;
      alreadyApplied = context.read<ApplyHistoryProvider>().hasApplied(job.id);
    } catch (_) {}

    if (!alreadyApplied) {
      _pendingApplyJob = job;
      _pendingApplyUserId = activeUserId;
      _didLeaveAppForApply = false;
    }

    final uri = Uri.parse(urlString);
    bool launched = false;
    if (widget.externalUrlLauncher != null) {
      launched = await widget.externalUrlLauncher!(uri);
    } else if (await canLaunchUrl(uri)) {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    }

    if (!launched) {
      _pendingApplyJob = null;
      _pendingApplyUserId = null;
      _didLeaveAppForApply = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open external job link.')),
        );
      }
    }
  }

  Future<void> _promptApplyConfirmation(
    JobModel job, {
    int? expectedUserId,
  }) async {
    // Abort if the signed-in account changed while the external browser was open.
    try {
      final currentUid = context.read<AuthProvider>().currentUser?.id;
      if (expectedUserId != null && currentUid != expectedUserId) return;
    } catch (_) {}

    _isConfirmDialogOpen = true;
    bool? confirmed;
    try {
      confirmed = await ApplyConfirmationDialog.show(context, job: job);
    } finally {
      _isConfirmDialogOpen = false;
    }

    if (confirmed != true || !mounted) return;

    // Record confirmed application with exact date, year & time strictly under
    // the active userId, and send the real-time confirmation notification.
    try {
      final userId = context.read<AuthProvider>().currentUser?.id;
      if (expectedUserId != null && userId != expectedUserId) return;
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
  }

  @override
  Widget build(BuildContext context) {
    final job = _fullJob ?? widget.job;
    final bookmarks = context.watch<BookmarksProvider>();
    final isSaved = bookmarks.isBookmarked(job.id);
    var hasApplied = false;
    try {
      hasApplied = context.watch<ApplyHistoryProvider>().hasApplied(job.id);
    } catch (_) {}
    final category = cleanJobCategory(job.jobCategory);
    final parseKey =
        '${job.id}|${job.description ?? ''}|${job.normalizedLocation ?? job.location}|${job.deadline ?? ''}';
    if (_cachedParsed == null || _cachedParseKey != parseKey) {
      _cachedParseKey = parseKey;
      _cachedParsed = JobDescriptionParser.parse(
        rawDescription: job.description,
        fallbackLocation: job.normalizedLocation ?? job.location,
        knownDeadline: job.deadline,
      );
    }
    final parsed = _cachedParsed!;

    final p = context.palette;
    final topContentPadding = FloatingGlassTopBar.contentTopPadding(context);
    return Scaffold(
      backgroundColor: p.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const SeasonAtmosphereBackdrop(),
          SingleChildScrollView(
            controller: _scrollController,
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(16, topContentPadding, 16, 124),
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
                const SizedBox(height: 10),

                // Card 2: Salary, Job Type, Experience & Work Mode
                StaggeredEntrance(
                  index: 1,
                  child: JobMetaCard(job: job),
                ),

                // Card 3: Required Skills (when available)
                if (job.skills.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  StaggeredEntrance(
                    index: 2,
                    child: _SkillsCard(skills: job.skills),
                  ),
                ],

                // Card 3b: Missing Skills (only shown when opened from AI Recommendations)
                if (widget.missingSkills.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  StaggeredEntrance(
                    index: 3,
                    child: JobMissingSkillsCard(
                      missingSkills: widget.missingSkills,
                    ),
                  ),
                ],

                // Card 4: Clean Job Description
                const SizedBox(height: 10),
                StaggeredEntrance(
                  index: 3,
                  child: JobDescriptionCard(
                    paragraphs: parsed.paragraphs,
                    isLoading: _isLoading,
                  ),
                ),

                // Card 5: Location & Interactive Google Maps Card
                const SizedBox(height: 10),
                StaggeredEntrance(
                  index: 4,
                  child: JobLocationMapCard(
                    address: parsed.address,
                    companyName: job.company,
                  ),
                ),

                // Card 6: Application & Contact Info (uses DB columns first, then parsed fallback)
                const SizedBox(height: 10),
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
                const SizedBox(height: 10),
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
          // Dynamic solid floating top bar (zero setState on scroll, 120fps smooth)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: FloatingGlassTopBar(
              title: context.l10n.jobDetails,
              scrolledTitle: job.title,
              scrollController: _scrollController,
              onBack: () => Navigator.of(context).maybePop(),
              trailingBuilder: (progress) => PressScale(
                onTap: () => bookmarks.toggleBookmark(job),
                pressedScale: 0.90,
                child: FloatingGlassCircle(
                  elevationProgress: progress,
                  tintColor: isSaved
                      ? p.accent.withValues(alpha: p.isDark ? 0.30 : 0.16)
                      : null,
                  borderTint: isSaved
                      ? p.accent.withValues(alpha: 0.48)
                      : null,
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
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: FloatingApplyBar(
              onApply: _launchApplyUrl,
              isApplied: hasApplied,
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
    return SnowCapOverlay(
      borderRadius: 22,
      thickness: 4.8,
      horizontalInset: 16,
      seed: job.id + 151,
      child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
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
      padding: const EdgeInsets.all(15),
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
