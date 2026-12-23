import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/company_model.dart';
import '../../../data/models/job_model.dart';
import '../../../data/repositories/companies_repository.dart';
import '../../../data/repositories/jobs_repository.dart';
import '../../../data/utils/job_feed_rotator.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/job_card.dart';
import '../../../shared/widgets/season_atmosphere_overlay.dart';
import '../../../shared/widgets/staggered_entrance.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../../home/widgets/filter_bottom_sheet.dart';
import '../../home/widgets/home_loading_skeleton.dart';
import '../../home/widgets/home_search_bar.dart';
import '../../matching/providers/matching_provider.dart';
import '../widgets/company_filter_chips.dart';
import '../widgets/job_list_icon.dart';

/// Thin screen coordinator for the full Job List with dynamic company chips
/// loaded directly from scraped companies in PostgreSQL.
class AllJobsScreen extends StatefulWidget {
  final JobsRepository? jobsRepository;
  final CompaniesRepository? companiesRepository;

  const AllJobsScreen({
    super.key,
    this.jobsRepository,
    this.companiesRepository,
  });

  @override
  State<AllJobsScreen> createState() => _AllJobsScreenState();
}

class _AllJobsScreenState extends State<AllJobsScreen> {
  late final JobsRepository _jobsRepository;
  late final CompaniesRepository _companiesRepository;
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  List<CompanyModel> _companies = const [];
  CompanyModel? _selectedCompany;

  String? _location;
  String? _category;
  String? _level;

  List<JobModel> _jobs = const [];
  int _totalJobs = 0;
  int _currentPage = 1;
  int _refreshCount = 0;
  static const int _pageSize = 20;

  bool _isLoadingCompanies = true;
  bool _isLoadingJobs = true;
  bool _isLoadingMore = false;
  String? _errorMessage;

  bool get _hasActiveFilters =>
      (_location != null && _location != 'All') ||
      (_category != null && _category != 'All') ||
      (_level != null && _level != 'All');

  @override
  void initState() {
    super.initState();
    _jobsRepository = widget.jobsRepository ?? JobsRepository();
    _companiesRepository = widget.companiesRepository ?? CompaniesRepository();
    _scrollController.addListener(_onScroll);
    _loadInitial();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial({bool isPullRefresh = false}) async {
    await Future.wait([
      _fetchCompanies(),
      _fetchJobs(refresh: true, rotateFresh: isPullRefresh),
    ]);
  }

  Future<void> _fetchCompanies() async {
    setState(() => _isLoadingCompanies = true);
    try {
      final list = await _companiesRepository.getActiveCompanies();
      if (!mounted) return;
      setState(() {
        _companies = list;
        _isLoadingCompanies = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingCompanies = false);
    }
  }

  Future<void> _fetchJobs({
    bool refresh = false,
    bool rotateFresh = false,
  }) async {
    final previousJobs = List<JobModel>.from(_jobs);
    if (refresh) _currentPage = 1;
    setState(() {
      _isLoadingJobs = true;
      _errorMessage = null;
    });

    try {
      final company = _selectedCompany;
      final keyword = _searchController.text.trim();

      if (company != null) {
        final companyJobs = await _companiesRepository.getCompanyJobs(
          company.id,
          limit: 50,
        );
        final filtered = companyJobs.where((j) {
          if (keyword.isNotEmpty) {
            final q = keyword.toLowerCase();
            final matchesKeyword = j.title.toLowerCase().contains(q) ||
                j.company.toLowerCase().contains(q) ||
                j.location.toLowerCase().contains(q) ||
                (j.jobCategory ?? '').toLowerCase().contains(q) ||
                j.skills.any((s) => s.toLowerCase().contains(q));
            if (!matchesKeyword) return false;
          }
          if (_location != null && _location != 'All') {
            if (!j.location.toLowerCase().contains(_location!.toLowerCase())) {
              return false;
            }
          }
          if (_category != null && _category != 'All') {
            if (!(j.jobCategory ?? '')
                .toLowerCase()
                .contains(_category!.toLowerCase())) {
              return false;
            }
          }
          if (_level != null && _level != 'All') {
            final lvl = _level!.toLowerCase();
            final jobLvl = j.experienceLevel.toLowerCase();
            if (!jobLvl.contains(lvl) && !j.title.toLowerCase().contains(lvl)) {
              return false;
            }
          }
          return true;
        }).toList();
        final finalList = rotateFresh && previousJobs.isNotEmpty
            ? JobFeedRotator.buildRefreshedFeed(
                previousJobs: previousJobs,
                latestPageJobs: filtered,
              )
            : filtered;
        if (!mounted) return;
        setState(() {
          _jobs = finalList;
          _totalJobs = finalList.length;
          _isLoadingJobs = false;
        });
      } else {
        final res = await _jobsRepository.getJobs(
          keyword: keyword.isEmpty ? null : keyword,
          location: _location,
          category: _category,
          level: _level,
          page: _currentPage,
          pageSize: _pageSize,
        );
        List<JobModel> finalJobs = res.jobs;
        if (rotateFresh && previousJobs.isNotEmpty && res.jobs.isNotEmpty) {
          _refreshCount++;
          final rotatedPage = JobFeedRotator.nextRotatedPage(
            refreshCount: _refreshCount,
            totalJobs: res.total,
            pageSize: _pageSize,
          );
          List<JobModel> rotatedJobs = const [];
          if (rotatedPage > 1) {
            try {
              final extra = await _jobsRepository.getJobs(
                keyword: keyword.isEmpty ? null : keyword,
                location: _location,
                category: _category,
                level: _level,
                page: rotatedPage,
                pageSize: _pageSize,
              );
              rotatedJobs = extra.jobs;
            } catch (_) {}
          }
          finalJobs = JobFeedRotator.buildRefreshedFeed(
            previousJobs: previousJobs,
            latestPageJobs: res.jobs,
            rotatedPageJobs: rotatedJobs,
          );
        }
        if (!mounted) return;
        setState(() {
          _jobs = finalJobs;
          _totalJobs = res.total;
          _isLoadingJobs = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Failed to load jobs. Pull down to retry.';
        _isLoadingJobs = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_selectedCompany != null) return;
    if (_isLoadingMore || _isLoadingJobs || _jobs.length >= _totalJobs) return;

    setState(() => _isLoadingMore = true);
    try {
      final nextPage = _currentPage + 1;
      final keyword = _searchController.text.trim();
      final res = await _jobsRepository.getJobs(
        keyword: keyword.isEmpty ? null : keyword,
        location: _location,
        category: _category,
        level: _level,
        page: nextPage,
        pageSize: _pageSize,
      );
      if (!mounted) return;
      final existingIds = _jobs.map((j) => j.id).toSet();
      final nextUnique = res.jobs.where((j) => existingIds.add(j.id)).toList();
      setState(() {
        _jobs = [..._jobs, ...nextUnique];
        _totalJobs = res.total;
        _currentPage = nextPage;
        _isLoadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingMore = false);
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 240) {
      _loadMore();
    }
  }

  void _selectCompany(CompanyModel? company) {
    if (_selectedCompany?.id == company?.id) return;
    setState(() => _selectedCompany = company);
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
    _fetchJobs(refresh: true);
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      _fetchJobs(refresh: true);
    });
  }

  void _openFilterDrawer() {
    FilterBottomSheet.show(
      context,
      currentLocation: _location,
      currentCategory: _category,
      currentLevel: _level,
      onApply: ({location, category, level}) {
        setState(() {
          _location = location;
          _category = category;
          _level = level;
        });
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          );
        }
        _fetchJobs(refresh: true);
      },
    );
  }

  Map<int, int> _matchScores(BuildContext context) {
    try {
      final provider = context.watch<MatchingProvider>();
      return {
        for (final rec in provider.recommendations) rec.job.id: rec.matchScore,
      };
    } catch (_) {
      return const {};
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bookmarksProvider = context.watch<BookmarksProvider>();
    final matchScores = _matchScores(context);

    final isSeasonOn = SeasonAtmosphereOverlay.isVisible(context);
    return Scaffold(
      backgroundColor: p.background,
      extendBodyBehindAppBar: isSeasonOn,
      appBar: AppBar(
        backgroundColor: isSeasonOn ? Colors.transparent : p.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: p.textPrimary,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        centerTitle: true,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            JobListIcon(size: 26, isLoading: _isLoadingJobs),
            const SizedBox(width: 8),
            Text(
              context.l10n.t('Job List', 'បញ្ជីការងារ'),
              style: AppTextStyles.h3.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: p.textPrimary,
              ),
            ),
          ],
        ),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const SeasonAtmosphereBackdrop(),
          Padding(
            padding: EdgeInsets.only(
              top: isSeasonOn
                  ? MediaQuery.paddingOf(context).top + kToolbarHeight
                  : 0,
            ),
            child: Column(
              children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
            child: HomeSearchBar(
              controller: _searchController,
              hasActiveFilters: _hasActiveFilters,
              hintText: context.l10n.searchJobsOrCompanies,
              onChanged: _onSearchChanged,
              onSubmitted: (_) {
                _searchDebounce?.cancel();
                _fetchJobs(refresh: true);
              },
              onClear: () {
                _searchDebounce?.cancel();
                _searchController.clear();
                _fetchJobs(refresh: true);
              },
              onFilterTap: _openFilterDrawer,
            ),
          ),
          CompanyFilterChips(
            companies: _companies,
            selectedCompany: _selectedCompany,
            isLoading: _isLoadingCompanies,
            onSelected: _selectCompany,
          ),
          const SizedBox(height: 10),
          Expanded(
            child: RefreshIndicator(
              color: p.accent,
              onRefresh: () => _loadInitial(isPullRefresh: true),
              child: _errorMessage != null && _jobs.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 80),
                        EmptyStateView(
                          icon: Icons.error_outline_rounded,
                          title: 'Unable to Load Jobs',
                          message: _errorMessage!,
                          actionText: 'Retry',
                          onAction: () => _fetchJobs(refresh: true),
                        ),
                      ],
                    )
                  : _isLoadingJobs && _jobs.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [HomeLoadingSkeleton()],
                        )
                      : !_isLoadingJobs && _jobs.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 80),
                            EmptyStateView(
                              icon: Icons.work_off_outlined,
                              title: context.l10n.noJobsFound,
                              message: context.l10n.t(
                                'Try selecting another company or clearing your search.',
                                'សូមជ្រើសរើសក្រុមហ៊ុនផ្សេង ឬសម្អាតការស្វែងរករបស់អ្នក។',
                              ),
                              actionText: context.l10n.t(
                                'Show All Companies',
                                'បង្ហាញគ្រប់ក្រុមហ៊ុន',
                              ),
                              onAction: () {
                                _searchController.clear();
                                setState(() {
                                  _location = null;
                                  _category = null;
                                  _level = null;
                                  _selectedCompany = null;
                                });
                                _fetchJobs(refresh: true);
                              },
                            ),
                          ],
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          physics: const BouncingScrollPhysics(
                            parent: AlwaysScrollableScrollPhysics(),
                          ),
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                          itemCount: _jobs.length + (_isLoadingMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index >= _jobs.length) {
                              return Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16),
                                child: Center(
                                  child: CircularProgressIndicator(
                                    color: p.accent,
                                  ),
                                ),
                              );
                            }
                            final job = _jobs[index];
                            final isSaved =
                                bookmarksProvider.isBookmarked(job.id);
                            return StaggeredEntrance(
                              key: ValueKey(
                                '${_selectedCompany?.id ?? 0}_${job.id}',
                              ),
                              index: index,
                              child: JobCard(
                                job: job,
                                matchScore: matchScores[job.id],
                                isBookmarked: isSaved,
                                onTap: () => Navigator.of(context).pushNamed(
                                  AppRouter.jobDetail,
                                  arguments: job,
                                ),
                                onBookmarkToggle: () =>
                                    bookmarksProvider.toggleBookmark(job),
                              ),
                            );
                          },
                        ),
            ),
          ),
        ],
      ),
          ),
        ],
      ),
    );
  }
}
