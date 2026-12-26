import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/job_model.dart';
import '../../../data/repositories/jobs_repository.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/floating_glass_top_bar.dart';
import '../../../shared/widgets/job_card.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/scroll_to_top_button.dart';
import '../../../shared/widgets/season_atmosphere_overlay.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';
import '../../../shared/widgets/staggered_entrance.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../../home/widgets/filter_bottom_sheet.dart';
import '../../home/widgets/home_loading_skeleton.dart';
import '../../home/widgets/home_search_bar.dart';
import '../../matching/providers/matching_provider.dart';
import '../widgets/explore_jobs_icon.dart';
import '../widgets/search_explore_section.dart';

/// Real-time bilingual (English + Khmer) Search & Explore tab with fast
/// 180ms debounced search, race-safe request sequencing, smooth fade+slide
/// state transitions, and cross-lingual backend search.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final _jobsRepository = JobsRepository();
  Timer? _debounce;
  int _requestSeq = 0;

  String? _location;
  String? _category;
  String? _level;

  bool _isLoading = false;
  bool _isLoadingMore = false;
  String? _errorMessage;
  List<JobModel> _results = [];
  int _total = 0;
  int _page = 1;
  static const int _pageSize = 30;
  final List<String> _recentSearches = [];

  bool get _hasMore => _results.length < _total;

  static const List<({String value, String label})> _quickLocations = [
    (value: 'All', label: 'All Locations'),
    (value: 'Phnom Penh', label: 'Phnom Penh'),
    (value: 'Siem Reap', label: 'Siem Reap'),
    (value: 'Battambang', label: 'Battambang'),
    (value: 'Remote', label: 'Remote'),
  ];

  bool get _hasQueryOrFilters =>
      _searchController.text.trim().isNotEmpty ||
      (_location != null && _location != 'All') ||
      (_category != null && _category != 'All') ||
      (_level != null && _level != 'All');

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_hasQueryOrFilters || _scrollController.positions.length != 1) return;
    final pos = _scrollController.positions.first;
    if (pos.pixels >= pos.maxScrollExtent - 280) {
      _loadMore();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scrollController.removeListener(_onScroll);
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    if (!_hasQueryOrFilters) {
      _requestSeq++;
      setState(() {
        _results = [];
        _total = 0;
        _isLoading = false;
        _errorMessage = null;
      });
      return;
    }
    // Instant subtle progress cue while debouncing 180ms for real-time feel
    if (!_isLoading) {
      setState(() => _isLoading = true);
    }
    _debounce = Timer(const Duration(milliseconds: 180), () {
      _runSearch(recordHistory: false);
    });
  }

  Future<void> _runSearch({bool recordHistory = true}) async {
    final keyword = _searchController.text.trim();
    if (recordHistory && keyword.isNotEmpty) {
      _recentSearches.removeWhere(
        (t) => t.toLowerCase() == keyword.toLowerCase(),
      );
      _recentSearches.insert(0, keyword);
      if (_recentSearches.length > 6) {
        _recentSearches.removeLast();
      }
    }

    if (!_hasQueryOrFilters) {
      _requestSeq++;
      setState(() {
        _results = [];
        _total = 0;
        _isLoading = false;
        _errorMessage = null;
      });
      return;
    }

    final seq = ++_requestSeq;
    _page = 1;
    setState(() {
      _isLoading = true;
      _isLoadingMore = false;
      _errorMessage = null;
    });

    try {
      final res = await _jobsRepository.getJobs(
        keyword: keyword.isEmpty ? null : keyword,
        location: _location,
        category: _category,
        level: _level,
        page: 1,
        pageSize: _pageSize,
      );
      // Ignore stale responses if the user kept typing
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _results = res.jobs;
        _total = res.total;
        _page = 1;
        _isLoading = false;
      });
      if (_scrollController.positions.length == 1 &&
          _scrollController.positions.first.pixels > 0) {
        _scrollController.jumpTo(0);
      }
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Could not search jobs right now. Please try again.';
      });
    }
  }

  Future<void> _loadMore() async {
    if (_isLoading || _isLoadingMore || !_hasMore || !_hasQueryOrFilters) return;
    final seq = _requestSeq;
    final nextPage = _page + 1;
    setState(() => _isLoadingMore = true);
    try {
      final keyword = _searchController.text.trim();
      final res = await _jobsRepository.getJobs(
        keyword: keyword.isEmpty ? null : keyword,
        location: _location,
        category: _category,
        level: _level,
        page: nextPage,
        pageSize: _pageSize,
      );
      if (!mounted || seq != _requestSeq) return;
      final existingIds = _results.map((j) => j.id).toSet();
      final merged = [
        ..._results,
        ...res.jobs.where((j) => existingIds.add(j.id)),
      ];
      setState(() {
        _results = merged;
        _total = res.total;
        _page = nextPage;
        _isLoadingMore = false;
      });
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      setState(() => _isLoadingMore = false);
    }
  }

  void _clearAll() {
    _debounce?.cancel();
    _requestSeq++;
    _searchController.clear();
    setState(() {
      _location = null;
      _category = null;
      _level = null;
      _results = [];
      _total = 0;
      _page = 1;
      _isLoading = false;
      _isLoadingMore = false;
      _errorMessage = null;
    });
  }

  void _openFilters() {
    FilterBottomSheet.show(
      context,
      currentLocation: _location,
      currentCategory: _category,
      currentLevel: _level,
      onApply: ({category, level, location}) {
        setState(() {
          _location = location;
          _category = category;
          _level = level;
        });
        _runSearch(recordHistory: false);
      },
    );
  }

  Map<int, int> _matchScores(BuildContext context) {
    try {
      final recs = context.watch<MatchingProvider>().recommendations;
      return {for (final r in recs) r.job.id: r.matchScore};
    } catch (_) {
      return const {};
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookmarks = context.watch<BookmarksProvider>();
    final matchScores = _matchScores(context);
    final showInitialSkeleton = _isLoading && _results.isEmpty;

    final p = context.palette;
    final topContentPadding = FloatingGlassTopBar.contentTopPadding(context);

    final scrollContent = CustomScrollView(
      controller: _scrollController,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(height: topContentPadding + 4),
        ),
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: HomeSearchBar(
                  controller: _searchController,
                  hintText: context.l10n.searchJobsHint,
                  hasActiveFilters:
                      (_location != null && _location != 'All') ||
                          (_category != null && _category != 'All') ||
                          (_level != null && _level != 'All'),
                  onChanged: _onSearchChanged,
                  onSubmitted: (_) => _runSearch(recordHistory: true),
                  onClear: _clearAll,
                  onFilterTap: _openFilters,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 38,
                child: ListView.separated(
                  clipBehavior: Clip.none,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: _quickLocations.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final loc = _quickLocations[index];
                    final l10n = context.l10n;
                    final displayLoc = switch (loc.value) {
                      'All' => l10n.t('All Locations', 'គ្រប់ទីតាំង'),
                      'Phnom Penh' => l10n.t('Phnom Penh', 'ភ្នំពេញ'),
                      'Siem Reap' => l10n.t('Siem Reap', 'សៀមរាប'),
                      'Battambang' => l10n.t('Battambang', 'បាត់ដំបង'),
                      'Remote' => l10n.t('Remote', 'ពីចម្ងាយ'),
                      _ => loc.label,
                    };
                    final selected = (_location ?? 'All') == loc.value;
                    return PressScale(
                      onTap: () {
                        setState(() => _location = loc.value);
                        _runSearch(recordHistory: false);
                      },
                      pressedScale: 0.95,
                      child: SnowCapOverlay(
                        borderRadius: 19,
                        thickness: 3.6,
                        horizontalInset: 10,
                        seed: 61 + index * 11,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: selected ? p.accent : p.surface,
                            borderRadius: BorderRadius.circular(19),
                            border: Border.all(
                              color: selected ? p.accent : p.border,
                            ),
                          ),
                          child: Text(
                            displayLoc,
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: selected ? Colors.white : p.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if ((_category != null && _category != 'All') ||
                  (_level != null && _level != 'All')) ...[
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (_category != null && _category != 'All')
                        _ActiveFilterChip(
                          label: _category!,
                          onRemove: () {
                            setState(() => _category = null);
                            _runSearch(recordHistory: false);
                          },
                        ),
                      if (_level != null && _level != 'All')
                        _ActiveFilterChip(
                          label: _level!,
                          onRemove: () {
                            setState(() => _level = null);
                            _runSearch(recordHistory: false);
                          },
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
            ],
          ),
        ),
        if (!_hasQueryOrFilters)
          SliverToBoxAdapter(
            child: SearchExploreSection(
              key: const ValueKey('explore'),
              recentSearches: _recentSearches,
              isKhmer: context.l10n.isKhmer,
              embeddedInScrollView: true,
              onSelectKeyword: (kw) {
                _searchController.text = kw;
                _searchController.selection =
                    TextSelection.collapsed(offset: kw.length);
                _runSearch(recordHistory: true);
              },
              onSelectCategory: (cat) {
                setState(() => _category = cat);
                _runSearch(recordHistory: false);
              },
              onClearRecent: () => setState(() => _recentSearches.clear()),
            ),
          )
        else if (showInitialSkeleton)
          const SliverToBoxAdapter(
            child: HomeLoadingSkeleton(),
          )
        else if (_errorMessage != null)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyStateView(
              key: const ValueKey('error'),
              icon: Icons.error_outline_rounded,
              title: 'Search Error',
              message: _errorMessage!,
              actionText: 'Retry',
              onAction: () => _runSearch(recordHistory: false),
            ),
          )
        else if (_results.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyStateView(
              key: const ValueKey('empty'),
              icon: Icons.search_off_rounded,
              title: context.l10n.noMatchingJobs,
              message: context.l10n.tryAnotherKeyword,
              actionText: context.l10n.clearSearch,
              onAction: _clearAll,
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 108),
            sliver: SliverList.builder(
              itemCount: _results.length + 1 + (_isLoadingMore ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      context.l10n.jobsFoundCount(_total),
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: p.textSecondary,
                      ),
                    ),
                  );
                }
                if (index > _results.length) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: p.accent,
                        ),
                      ),
                    ),
                  );
                }
                final job = _results[index - 1];
                return AnimatedOpacity(
                  opacity: _isLoading ? 0.65 : 1.0,
                  duration: const Duration(milliseconds: 160),
                  child: StaggeredEntrance(
                    key: ValueKey('job-${job.id}'),
                    index: index - 1,
                    child: JobCard(
                      job: job,
                      matchScore: matchScores[job.id],
                      isBookmarked: bookmarks.isBookmarked(job.id),
                      onTap: () => Navigator.pushNamed(
                        context,
                        AppRouter.jobDetail,
                        arguments: job,
                      ),
                      onApply: () => Navigator.pushNamed(
                        context,
                        AppRouter.jobDetail,
                        arguments: job,
                      ),
                      onBookmarkToggle: () => bookmarks.toggleBookmark(job),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );

    return Scaffold(
      backgroundColor:
          SeasonAtmosphereOverlay.scaffoldColor(context, p.background),
      body: Stack(
        children: [
          // Keep RefreshIndicator stably mounted so CustomScrollView never
          // detaches/re-attaches _scrollController when toggling search queries.
          RefreshIndicator(
            color: p.accent,
            edgeOffset: topContentPadding,
            notificationPredicate: _hasQueryOrFilters
                ? defaultScrollNotificationPredicate
                : (_) => false,
            onRefresh: () async {
              if (_hasQueryOrFilters) {
                await _runSearch(recordHistory: false);
              }
            },
            child: scrollContent,
          ),
          // Compact solid floating pill fitting Explore Jobs (no hard cut)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: FloatingGlassTopBar(
              title: context.l10n.exploreJobs,
              titleLeading: ExploreJobsIcon(
                size: 24,
                isSearching: _isLoading,
              ),
              scrollController: _scrollController,
            ),
          ),
          ScrollToTopButton(controller: _scrollController),
        ],
      ),
    );
  }
}

class _ActiveFilterChip extends StatelessWidget {
  final String label;
  final VoidCallback onRemove;

  const _ActiveFilterChip({
    required this.label,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: p.accentSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: AppTextStyles.caption.copyWith(
              fontWeight: FontWeight.w700,
              color: p.accent,
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: onRemove,
            child: Icon(
              Icons.close_rounded,
              size: 15,
              color: p.accent,
            ),
          ),
        ],
      ),
    );
  }
}
