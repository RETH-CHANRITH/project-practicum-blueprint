import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/job_card.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../providers/jobs_provider.dart';
import '../widgets/filter_bottom_sheet.dart';

/// SCR-03: Home Job Feed with search and multi-source filtering.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  final List<String> _sources = [
    'All',
    'JobNet',
    'BongThom',
    'Khmer24',
    'Telegram',
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final jobsProvider = context.read<JobsProvider>();
      if (jobsProvider.jobs.isEmpty) {
        jobsProvider.fetchJobs();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      context.read<JobsProvider>().loadMoreJobs();
    }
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

    return Scaffold(
      appBar: AppBar(
        title: Text('Find Jobs', style: AppTextStyles.h2),
        actions: [
          IconButton(
            icon: Stack(
              children: [
                const Icon(Icons.filter_list),
                if (jobsProvider.hasActiveFilters)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            onPressed: () => _openFilters(context),
          ),
        ],
      ),
      body: Column(
        children: [
          // Search Input Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search jobs, titles, or companies...',
                prefixIcon: const Icon(Icons.search, color: AppColors.textSecondary),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          jobsProvider.setKeyword(null);
                        },
                      )
                    : null,
              ),
              onSubmitted: (query) => jobsProvider.setKeyword(query),
            ),
          ),

          // Multi-Source Filter Chips
          SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: _sources.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final source = _sources[index];
                final isSelected =
                    (jobsProvider.selectedSource ?? 'All') == source;
                return ChoiceChip(
                  label: Text(source),
                  selected: isSelected,
                  onSelected: (_) => jobsProvider.setSourceFilter(source),
                );
              },
            ),
          ),
          const SizedBox(height: 8),

          // Job Feed List
          Expanded(
            child: jobsProvider.isLoading && jobsProvider.jobs.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : jobsProvider.errorMessage != null && jobsProvider.jobs.isEmpty
                    ? EmptyStateView(
                        icon: Icons.error_outline,
                        title: 'Unable to Load Jobs',
                        message: jobsProvider.errorMessage!,
                        actionText: 'Retry',
                        onAction: () => jobsProvider.fetchJobs(refresh: true),
                      )
                    : jobsProvider.jobs.isEmpty
                        ? EmptyStateView(
                            icon: Icons.search_off,
                            title: 'No Jobs Found',
                            message: 'Try adjusting your search query or filters.',
                            actionText: 'Clear Filters',
                            onAction: () {
                              _searchController.clear();
                              jobsProvider.clearFilters();
                            },
                          )
                        : RefreshIndicator(
                            onRefresh: () => jobsProvider.fetchJobs(refresh: true),
                            child: ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.all(16),
                              itemCount: jobsProvider.jobs.length +
                                  (jobsProvider.isLoadingMore ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index >= jobsProvider.jobs.length) {
                                  return const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(16.0),
                                      child: CircularProgressIndicator(),
                                    ),
                                  );
                                }
                                final job = jobsProvider.jobs[index];
                                final isSaved = bookmarksProvider.isBookmarked(job.id);

                                return JobCard(
                                  job: job,
                                  isBookmarked: isSaved,
                                  onTap: () {
                                    Navigator.pushNamed(
                                      context,
                                      AppRouter.jobDetail,
                                      arguments: job,
                                    );
                                  },
                                  onBookmarkToggle: () {
                                    bookmarksProvider.toggleBookmark(job);
                                  },
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
