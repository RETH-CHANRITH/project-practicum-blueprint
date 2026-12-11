import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/job_model.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/job_card.dart';
import '../../../shared/widgets/scroll_to_top_button.dart';
import '../../../shared/widgets/staggered_entrance.dart';
import '../../auth/providers/auth_provider.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../../matching/providers/matching_provider.dart';
import '../providers/jobs_provider.dart';
import '../providers/location_provider.dart';
import '../widgets/filter_bottom_sheet.dart';
import '../widgets/home_header.dart';
import '../widgets/home_loading_skeleton.dart';
import '../widgets/home_search_bar.dart';
import '../widgets/home_section_header.dart';
import '../widgets/home_source_chips.dart';
import '../widgets/suggested_jobs_deck.dart';

/// SCR-03: Clean, dynamic Home Job Feed with location header, rounded search
/// bar, source filter pills, stacked Suggested Jobs deck, and Job List cards.
class HomeScreen extends StatefulWidget {
  final VoidCallback? onSeeAllMatches;

  const HomeScreen({super.key, this.onSeeAllMatches});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _searchDebounce;

  static const List<String> _sources = [
    'All',
    'Telegram',
    'BongThom',
    'LinkedIn',
    'JobNet',
    'Khmer24',
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final jobsProvider = context.read<JobsProvider>();
      if (jobsProvider.jobs.isEmpty && !jobsProvider.isLoading) {
        jobsProvider.fetchJobs();
      }
      final matchingProvider = _tryReadMatching(listen: false);
      if (matchingProvider != null &&
          matchingProvider.recommendations.isEmpty &&
          !matchingProvider.isLoading) {
        matchingProvider.fetchRecommendations();
      }
      _tryReadLocation(listen: false)?.startLiveTracking();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onHomeSearchChanged(String value) {
    _searchDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      context.read<JobsProvider>().setKeyword(null);
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      context.read<JobsProvider>().setKeyword(trimmed);
    });
  }

  AuthProvider? _tryWatchAuth() {
    try {
      return context.watch<AuthProvider>();
    } catch (_) {
      return null;
    }
  }

  LocationProvider? _tryReadLocation({required bool listen}) {
    try {
      return listen
          ? context.watch<LocationProvider>()
          : context.read<LocationProvider>();
    } catch (_) {
      return null;
    }
  }

  MatchingProvider? _tryReadMatching({required bool listen}) {
    try {
      return listen
          ? context.watch<MatchingProvider>()
          : context.read<MatchingProvider>();
    } catch (_) {
      return null;
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      context.read<JobsProvider>().loadMoreJobs();
    }
  }

  Future<void> _onRefresh() async {
    final jobsProvider = context.read<JobsProvider>();
    final matchingProvider = _tryReadMatching(listen: false);
    await Future.wait([
      jobsProvider.fetchJobs(refresh: true),
      if (matchingProvider != null) matchingProvider.fetchRecommendations(),
    ]);
  }

  void _openJobDetail(JobModel job) {
    Navigator.pushNamed(
      context,
      AppRouter.jobDetail,
      arguments: job,
    );
  }

  void _openFilters(BuildContext context) {
    final jobsProvider = context.read<JobsProvider>();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => FilterBottomSheet(
        currentLocation: jobsProvider.location,
        currentCategory: jobsProvider.category,
        currentLevel: jobsProvider.level,
        onApply: ({category, level, location}) {
          jobsProvider.applyFilters(
            category: category,
            level: level,
            location: location,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final jobsProvider = context.watch<JobsProvider>();
    final bookmarksProvider = context.watch<BookmarksProvider>();
    final authProvider = _tryWatchAuth();
    final matchingProvider = _tryReadMatching(listen: true);
    final locationProvider = _tryReadLocation(listen: true);

    final profile = authProvider?.currentProfile;
    final user = authProvider?.currentUser;
    final displayName = (profile != null && profile.fullName.trim().isNotEmpty)
        ? profile.fullName.trim()
        : (user != null && user.email.isNotEmpty
            ? user.email.split('@').first
            : 'Candidate');
    final hasManualLocationFilter = jobsProvider.location != null &&
        jobsProvider.location!.isNotEmpty &&
        jobsProvider.location != 'All';
    final liveProvince = locationProvider?.detectedProvince;
    final isShowingLiveGps = !hasManualLocationFilter &&
        liveProvince != null &&
        (locationProvider?.isTrackingLive ?? false);
    final activeLocation = hasManualLocationFilter
        ? jobsProvider.location!
        : (liveProvince ??
            (profile != null && profile.preferredLocation.isNotEmpty
                ? profile.preferredLocation
                : 'Phnom Penh'));

    final recommendations = matchingProvider?.recommendations ?? const [];
    final matchScoresByJobId = <int, int>{
      for (final rec in recommendations) rec.job.id: rec.matchScore,
    };

    final suggestedItems = <({JobModel job, int? matchScore})>[
      ...jobsProvider.jobs
          .map((job) => (job: job, matchScore: matchScoresByJobId[job.id])),
    ];
    final hasSearchQuery = _searchController.text.trim().isNotEmpty;

    final p = context.palette;
    return Scaffold(
      backgroundColor: p.background,
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: RefreshIndicator(
          color: p.accent,
          onRefresh: _onRefresh,
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                      child: StaggeredEntrance(
                        index: 0,
                        child: HomeHeader(
                          name: displayName,
                          location: activeLocation,
                          isLiveLocation: isShowingLiveGps,
                          onLocationTap: () => _openFilters(context),
                          onNotificationsTap: () => Navigator.pushNamed(
                            context,
                            AppRouter.notifications,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: StaggeredEntrance(
                        index: 1,
                        child: HomeSearchBar(
                          controller: _searchController,
                          hintText: context.l10n.searchJobsHint,
                          hasActiveFilters: jobsProvider.hasActiveFilters,
                          onChanged: _onHomeSearchChanged,
                          onSubmitted: (val) {
                            _searchDebounce?.cancel();
                            jobsProvider.setKeyword(val);
                          },
                          onClear: () {
                            _searchDebounce?.cancel();
                            _searchController.clear();
                            jobsProvider.setKeyword(null);
                          },
                          onFilterTap: () => _openFilters(context),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    StaggeredEntrance(
                      index: 2,
                      child: HomeSourceChips(
                        sources: _sources,
                        selected: jobsProvider.selectedSource ?? 'All',
                        onSelected: jobsProvider.setSourceFilter,
                      ),
                    ),
                  ],
                ),
              ),
              if (jobsProvider.isLoading && jobsProvider.jobs.isEmpty)
                const SliverToBoxAdapter(child: HomeLoadingSkeleton())
              else if (jobsProvider.errorMessage != null &&
                  jobsProvider.jobs.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyStateView(
                    icon: Icons.error_outline_rounded,
                    title: 'Unable to Load Jobs',
                    message: jobsProvider.errorMessage!,
                    actionText: 'Retry',
                    onAction: () => jobsProvider.fetchJobs(refresh: true),
                  ),
                )
              else ...[
                if (suggestedItems.isNotEmpty && !hasSearchQuery)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          HomeSectionHeader(
                            title: context.l10n.suggestedJobs,
                          ),
                          const SizedBox(height: 2),
                          SuggestedJobsDeck(
                            items: suggestedItems,
                            isBookmarked: bookmarksProvider.isBookmarked,
                            onViewJob: _openJobDetail,
                            onBookmarkToggle: bookmarksProvider.toggleBookmark,
                            onIndexChanged: (index) {
                              if (index >= jobsProvider.jobs.length - 3) {
                                jobsProvider.loadMoreJobs();
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        HomeSectionHeader(
                          title: (jobsProvider.selectedSource == null ||
                                  jobsProvider.selectedSource == 'All')
                              ? context.l10n.t('Job List', 'បញ្ជីការងារ')
                              : '${jobsProvider.selectedSource} ${context.l10n.t('Jobs', 'ការងារ')}',
                          actionLabel: jobsProvider.hasActiveFilters
                              ? context.l10n.clearFilters
                              : context.l10n.seeAll,
                          onAction: () {
                            if (jobsProvider.hasActiveFilters) {
                              _searchController.clear();
                              jobsProvider.clearFilters();
                            } else {
                              Navigator.of(context).pushNamed(AppRouter.allJobs);
                            }
                          },
                        ),
                        AnimatedOpacity(
                          opacity: jobsProvider.isLoading ? 1.0 : 0.0,
                          duration: const Duration(milliseconds: 220),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                            child: ClipRRect(
                              borderRadius:
                                  const BorderRadius.all(Radius.circular(4)),
                              child: LinearProgressIndicator(
                                minHeight: 2.5,
                                color: p.accent,
                                backgroundColor: p.border,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (jobsProvider.jobs.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyStateView(
                      icon: Icons.search_off_rounded,
                      title: context.l10n.noJobsFound,
                      message: context.l10n.tryAdjustingSearch,
                      actionText: context.l10n.clearFilters,
                      onAction: () {
                        _searchController.clear();
                        jobsProvider.clearFilters();
                      },
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 108),
                    sliver: SliverList.builder(
                      itemCount: jobsProvider.jobs.length +
                          (jobsProvider.isLoadingMore ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index >= jobsProvider.jobs.length) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                              child: CircularProgressIndicator(
                                color: p.accent,
                              ),
                            ),
                          );
                        }
                        final job = jobsProvider.jobs[index];
                        final isSaved = bookmarksProvider.isBookmarked(job.id);
                        return StaggeredEntrance(
                          key: ValueKey(
                            '${jobsProvider.selectedSource ?? 'All'}_${job.id}',
                          ),
                          index: index,
                          child: JobCard(
                            job: job,
                            matchScore: matchScoresByJobId[job.id],
                            isBookmarked: isSaved,
                            onTap: () => _openJobDetail(job),
                            onApply: () => _openJobDetail(job),
                            onBookmarkToggle: () =>
                                bookmarksProvider.toggleBookmark(job),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
          ScrollToTopButton(controller: _scrollController),
        ],
      ),
    );
  }
}
