import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/job_model.dart';
import '../../../shared/widgets/floating_glass_top_bar.dart';
import '../../../shared/widgets/scroll_to_top_button.dart';
import '../../../shared/widgets/season_atmosphere_overlay.dart';
import '../../auth/providers/auth_provider.dart';
import '../../matching/providers/matching_provider.dart';
import '../providers/bookmarks_provider.dart';
import '../widgets/saved_jobs_empty_state.dart';
import '../widgets/saved_jobs_header.dart';
import '../widgets/saved_jobs_icon.dart';
import '../widgets/saved_undo_toast.dart';
import '../widgets/swipeable_saved_job_card.dart';

/// SCR-06: Thin screen coordinator for Saved Jobs with swipe-to-delete + undo,
/// live heart toggle, dynamic source chips, and smooth Apply navigation.
class BookmarksScreen extends StatefulWidget {
  final VoidCallback? onBrowseJobs;

  const BookmarksScreen({super.key, this.onBrowseJobs});

  @override
  State<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends State<BookmarksScreen> {
  final _scrollController = ScrollController();
  String _selectedSource = 'All';
  JobModel? _lastRemovedJob;
  Timer? _undoTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      if (auth.isAuthenticated) {
        context.read<BookmarksProvider>().fetchBookmarks();
      }
    });
  }

  @override
  void dispose() {
    _undoTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _removeWithUndo(BookmarksProvider bookmarks, JobModel job) {
    bookmarks.toggleBookmark(job);
    _undoTimer?.cancel();
    setState(() => _lastRemovedJob = job);
    _undoTimer = Timer(const Duration(milliseconds: 3500), () {
      if (!mounted) return;
      setState(() => _lastRemovedJob = null);
    });
  }

  void _handleUndo(BookmarksProvider bookmarks) {
    final job = _lastRemovedJob;
    _undoTimer?.cancel();
    setState(() => _lastRemovedJob = null);
    if (job != null && !bookmarks.isBookmarked(job.id)) {
      bookmarks.toggleBookmark(job);
    }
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

  List<String> _availableSources(List<JobModel> jobs) {
    final unique = <String>{};
    for (final j in jobs) {
      if (j.source.trim().isNotEmpty) unique.add(j.source.trim());
    }
    return ['All', ...unique];
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final bookmarks = context.watch<BookmarksProvider>();

    final p = context.palette;

    final bg = SeasonAtmosphereOverlay.scaffoldColor(context, p.background);

    if (!auth.isAuthenticated) {
      return Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: bg,
          elevation: 0,
          centerTitle: true,
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SavedJobsIcon(size: 26, savedCount: 0),
              const SizedBox(width: 8),
              Text(
                'Saved Jobs',
                style: AppTextStyles.h2.copyWith(color: p.textPrimary),
              ),
            ],
          ),
        ),
        body: SavedJobsEmptyState(
          icon: Icons.favorite_border_rounded,
          title: 'Sign In to Save Jobs',
          message:
              'Save interesting vacancies and sync them across your devices.',
          actionText: 'Sign In',
          onAction: () => Navigator.pushNamed(context, AppRouter.login),
        ),
      );
    }

    final allSaved = bookmarks.bookmarks;
    final sources = _availableSources(allSaved);
    final activeSource =
        sources.contains(_selectedSource) ? _selectedSource : 'All';
    final visibleJobs = activeSource == 'All'
        ? allSaved
        : allSaved
            .where((j) =>
                j.source.toLowerCase() == activeSource.toLowerCase())
            .toList();
    final matchScores = _matchScores(context);

    final topContentPadding = FloatingGlassTopBar.contentTopPadding(context);

    return Scaffold(
      backgroundColor: bg,
      body: Stack(
        children: [
          if (bookmarks.isLoading && allSaved.isEmpty)
            Center(
              child: CircularProgressIndicator(color: p.accent),
            )
          else if (allSaved.isEmpty)
            Padding(
              padding: EdgeInsets.only(top: topContentPadding),
              child: SavedJobsEmptyState(
                icon: Icons.favorite_border_rounded,
                title: context.l10n.noSavedJobs,
                message: context.l10n.noSavedJobsMsg,
                actionText: context.l10n.navHome,
                onAction: () {
                  if (widget.onBrowseJobs != null) {
                    widget.onBrowseJobs!();
                  } else {
                    Navigator.pushNamed(context, AppRouter.allJobs);
                  }
                },
              ),
            )
          else ...[
            RefreshIndicator(
              color: p.accent,
              edgeOffset: topContentPadding,
              onRefresh: () => bookmarks.fetchBookmarks(),
              child: CustomScrollView(
                controller: _scrollController,
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                slivers: [
                  SliverToBoxAdapter(
                    child: SizedBox(height: topContentPadding),
                  ),
                  SliverToBoxAdapter(
                    child: SavedJobsHeader(
                      sources: sources,
                      selectedSource: activeSource,
                      onSourceSelected: (s) =>
                          setState(() => _selectedSource = s),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 108),
                    sliver: SliverList.builder(
                      itemCount: visibleJobs.length,
                      itemBuilder: (context, index) {
                        final job = visibleJobs[index];
                        return SwipeableSavedJobCard(
                          job: job,
                          index: index,
                          matchScore: matchScores[job.id],
                          onTap: () => Navigator.pushNamed(
                            context,
                            AppRouter.jobDetail,
                            arguments: job,
                          ),
                          onRemove: () => _removeWithUndo(bookmarks, job),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            ScrollToTopButton(controller: _scrollController),
          ],
          // Compact solid floating pill fitting Saved Jobs (no hard cut)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: FloatingGlassTopBar(
              title: context.l10n.savedJobs,
              titleLeading: SavedJobsIcon(
                size: 24,
                savedCount: allSaved.length,
              ),
              scrollController: _scrollController,
            ),
          ),
          SavedUndoToast(
            jobTitle: _lastRemovedJob?.title,
            onUndo: () => _handleUndo(bookmarks),
            onDismiss: () {
              _undoTimer?.cancel();
              setState(() => _lastRemovedJob = null);
            },
          ),
        ],
      ),
    );
  }
}
