import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../data/models/company_model.dart';
import '../../../data/models/job_model.dart';
import '../../../data/repositories/companies_repository.dart';
import '../../../shared/widgets/company_avatar.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/job_card.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/staggered_entrance.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';

/// Arguments passed when opening CompanyProfileScreen for zero-flash header rendering.
class CompanyProfileArgs {
  final int companyId;
  final String? initialName;
  final String? initialLogoUrl;

  const CompanyProfileArgs({
    required this.companyId,
    this.initialName,
    this.initialLogoUrl,
  });
}

/// Live Company Profile screen powered by `GET /api/v1/companies/{id}` and
/// `GET /api/v1/companies/{id}/jobs`, displaying clean one-by-one solid cards.
class CompanyProfileScreen extends StatefulWidget {
  final CompanyProfileArgs args;

  const CompanyProfileScreen({super.key, required this.args});

  @override
  State<CompanyProfileScreen> createState() => _CompanyProfileScreenState();
}

class _CompanyProfileScreenState extends State<CompanyProfileScreen> {
  final _repo = CompaniesRepository();
  CompanyModel? _company;
  List<JobModel> _jobs = const [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCompanyData();
  }

  Future<void> _loadCompanyData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _repo.getCompany(widget.args.companyId),
        _repo.getCompanyJobs(widget.args.companyId),
      ]);
      if (!mounted) return;
      setState(() {
        _company = results[0] as CompanyModel;
        _jobs = results[1] as List<JobModel>;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Could not load company profile right now.';
      });
    }
  }

  Future<void> _openWebsite(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return;
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookmarks = context.watch<BookmarksProvider>();
    final displayName =
        _company?.name ?? widget.args.initialName ?? 'Company Profile';
    final displayLogo = _company?.logoUrl ?? widget.args.initialLogoUrl;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Top bar matching JobDetailScreen
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
              child: Row(
                children: [
                  PressScale(
                    onTap: () => Navigator.of(context).maybePop(),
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
                  const Expanded(
                    child: Center(
                      child: Text(
                        'Company Profile',
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 42),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadCompanyData,
                color: AppColors.primary,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Card 1: Company Identity Header Card
                      StaggeredEntrance(
                        index: 0,
                        child: _CompanyHeaderCard(
                          name: displayName,
                          logoUrl: displayLogo,
                          industry: _company?.industry,
                          headquarters: _company?.headquarters ?? 'Phnom Penh',
                          isVerified: _company?.isVerified ?? false,
                          websiteUrl: _company?.websiteUrl,
                          onOpenWebsite: _company?.websiteUrl != null
                              ? () => _openWebsite(_company!.websiteUrl!)
                              : null,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Card 2: Bento Stats Row
                      StaggeredEntrance(
                        index: 1,
                        child: Row(
                          children: [
                            Expanded(
                              child: _CompanyStatTile(
                                label: 'OPEN JOBS',
                                value: _isLoading
                                    ? '—'
                                    : '${_company?.activeJobsCount ?? _jobs.length}',
                                icon: Icons.work_rounded,
                                accentColor: AppColors.primary,
                                accentBg: const Color(0xFFEEF5FF),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _CompanyStatTile(
                                label: 'HEADQUARTERS',
                                value: _company?.headquarters ?? 'Phnom Penh',
                                icon: Icons.location_city_rounded,
                                accentColor: const Color(0xFF059669),
                                accentBg: const Color(0xFFECFDF5),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Card 3: About Company (when description exists)
                      if (_company?.description != null &&
                          _company!.description!.trim().isNotEmpty) ...[
                        const SizedBox(height: 16),
                        StaggeredEntrance(
                          index: 2,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(20),
                              border:
                                  Border.all(color: const Color(0xFFE8EFF7)),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF0F172A)
                                      .withValues(alpha: 0.03),
                                  blurRadius: 14,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'About Company',
                                  style: AppTextStyles.h3.copyWith(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _company!.description!.trim(),
                                  style: AppTextStyles.body.copyWith(
                                    fontSize: 14,
                                    height: 1.6,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: 22),
                      Text(
                        'Open Positions',
                        style: AppTextStyles.h3.copyWith(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),

                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        child: _isLoading
                            ? const Padding(
                                key: ValueKey('loading'),
                                padding: EdgeInsets.symmetric(vertical: 28),
                                child: Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: AppColors.primary,
                                  ),
                                ),
                              )
                            : _error != null
                                ? EmptyStateView(
                                    key: const ValueKey('error'),
                                    icon: Icons.error_outline_rounded,
                                    title: 'Unable to Load',
                                    message: _error!,
                                    actionText: 'Retry',
                                    onAction: _loadCompanyData,
                                  )
                                : _jobs.isEmpty
                                    ? const EmptyStateView(
                                        key: ValueKey('empty'),
                                        icon: Icons.work_off_outlined,
                                        title: 'No Active Positions',
                                        message:
                                            'This employer has no other active vacancies right now.',
                                      )
                                    : Column(
                                        key: const ValueKey('jobs'),
                                        children: [
                                          for (int i = 0; i < _jobs.length; i++)
                                            StaggeredEntrance(
                                              index: i,
                                              child: JobCard(
                                                job: _jobs[i],
                                                isBookmarked: bookmarks
                                                    .isBookmarked(_jobs[i].id),
                                                onTap: () =>
                                                    Navigator.pushNamed(
                                                  context,
                                                  AppRouter.jobDetail,
                                                  arguments: _jobs[i],
                                                ),
                                                onApply: () =>
                                                    Navigator.pushNamed(
                                                  context,
                                                  AppRouter.jobDetail,
                                                  arguments: _jobs[i],
                                                ),
                                                onBookmarkToggle: () =>
                                                    bookmarks
                                                        .toggleBookmark(_jobs[i]),
                                              ),
                                            ),
                                        ],
                                      ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompanyHeaderCard extends StatelessWidget {
  final String name;
  final String? logoUrl;
  final String? industry;
  final String headquarters;
  final bool isVerified;
  final String? websiteUrl;
  final VoidCallback? onOpenWebsite;

  const _CompanyHeaderCard({
    required this.name,
    this.logoUrl,
    this.industry,
    required this.headquarters,
    required this.isVerified,
    this.websiteUrl,
    this.onOpenWebsite,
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
            color: const Color(0xFF0F172A).withValues(alpha: 0.035),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CompanyAvatar(company: name, logoUrl: logoUrl, size: 58),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.h2.copyWith(
                        fontSize: 19,
                        height: 1.22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (isVerified) ...[
                          const Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Verified Employer',
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ] else
                          Text(
                            headquarters,
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if ((industry != null && industry!.trim().isNotEmpty) ||
              onOpenWebsite != null) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (industry != null && industry!.trim().isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      industry!,
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                if (onOpenWebsite != null)
                  PressScale(
                    onTap: onOpenWebsite!,
                    pressedScale: 0.95,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF5FF),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.language_rounded,
                            size: 14,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Visit Website',
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 3),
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
          ],
        ],
      ),
    );
  }
}

class _CompanyStatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color accentColor;
  final Color accentBg;

  const _CompanyStatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.accentColor,
    required this.accentBg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 15),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accentBg,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 17, color: accentColor),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.body.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
