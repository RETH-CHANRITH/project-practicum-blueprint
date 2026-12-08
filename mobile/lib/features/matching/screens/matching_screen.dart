import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/match_recommendation.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/job_card.dart';
import '../../../shared/widgets/scroll_to_top_button.dart';
import '../../../shared/widgets/staggered_entrance.dart';
import '../../auth/providers/auth_provider.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../../home/widgets/home_loading_skeleton.dart';
import '../../jobs/screens/job_detail_screen.dart';
import '../providers/matching_provider.dart';
import '../widgets/ai_career_chat_sheet.dart';
import '../widgets/ai_robot_avatar.dart';
import '../widgets/floating_ai_bubble.dart';
import '../widgets/match_filter_chips.dart';

/// SCR-05: Thin screen coordinator for AI Recommendations & JobMatch AI Agent.
class MatchingScreen extends StatefulWidget {
  const MatchingScreen({super.key});

  @override
  State<MatchingScreen> createState() => _MatchingScreenState();
}

class _MatchingScreenState extends State<MatchingScreen>
    with AutomaticKeepAliveClientMixin {
  final _scrollController = ScrollController();
  String _selectedFilter = 'All Matches';
  bool _isChatOpen = false;

  @override
  bool get wantKeepAlive => true;

  Future<void> _openAiChat({Offset? origin}) async {
    if (_isChatOpen) return;
    setState(() => _isChatOpen = true);
    await AiCareerChatSheet.show(
      context,
      originGlobalCenter: origin,
    );
    if (mounted) {
      setState(() => _isChatOpen = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      final matching = context.read<MatchingProvider>();
      if (auth.isAuthenticated &&
          matching.recommendations.isEmpty &&
          !matching.isLoading) {
        matching.fetchRecommendations();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  List<MatchRecommendation> _applyFilter(List<MatchRecommendation> items) {
    final List<MatchRecommendation> base;
    switch (_selectedFilter) {
      case 'Strong Fit':
        base = items.where((r) => r.matchScore >= 70).toList();
      case 'Good Fit':
        base = items.where((r) => r.matchScore >= 40).toList();
      case 'Internships':
        base = items.where((r) {
          final level = r.job.experienceLevel.toLowerCase();
          final type = r.job.jobType.toLowerCase();
          final title = r.job.title.toLowerCase();
          return level.contains('intern') ||
              type.contains('intern') ||
              title.contains('intern');
        }).toList();
      default:
        base = List<MatchRecommendation>.from(items);
    }
    // Surface jobs with real matched/missing skill breakdowns first so
    // skill-matched roles (e.g. Flutter Developer) appear right at the top.
    base.sort((a, b) {
      final aHasMatched = a.matchedSkills.isNotEmpty ? 1 : 0;
      final bHasMatched = b.matchedSkills.isNotEmpty ? 1 : 0;
      if (aHasMatched != bHasMatched) return bHasMatched.compareTo(aHasMatched);
      return b.rankingScore.compareTo(a.rankingScore);
    });
    return base;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final auth = context.watch<AuthProvider>();
    final matching = context.watch<MatchingProvider>();
    final bookmarks = context.watch<BookmarksProvider>();

    final p = context.palette;

    if (!auth.isAuthenticated) {
      return Scaffold(
        backgroundColor: p.background,
        appBar: AppBar(
          backgroundColor: p.background,
          elevation: 0,
          centerTitle: true,
          title: Text(
            'AI Matches',
            style: AppTextStyles.h2.copyWith(color: p.textPrimary),
          ),
        ),
        body: EmptyStateView(
          icon: Icons.auto_awesome_rounded,
          title: 'Sign In for AI Matches',
          message:
              'Sign in to let JobMatch AI rank vacancies by your skills and chat with your Career Agent.',
          actionText: 'Sign In',
          onAction: () => Navigator.pushNamed(context, AppRouter.login),
        ),
      );
    }

    final allRecs = matching.recommendations;
    final filteredRecs = _applyFilter(allRecs);

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        backgroundColor: p.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AiRobotAvatar(
              size: 36,
              emotion: matching.isLoading
                  ? AiRobotEmotion.thinking
                  : AiRobotEmotion.happy,
              showThinkingDots: false,
            ),
            const SizedBox(width: 8),
            Text(
              context.l10n.aiRecommendations,
              style: AppTextStyles.h2.copyWith(color: p.textPrimary),
            ),
          ],
        ),
      ),
      body: matching.errorMessage != null && allRecs.isEmpty
          ? EmptyStateView(
              icon: Icons.error_outline_rounded,
              title: 'Recommendation Error',
              message: matching.errorMessage!,
              actionText: 'Retry',
              onAction: () => matching.fetchRecommendations(),
            )
          : Stack(
              children: [
                RefreshIndicator(
                  color: p.accent,
                  onRefresh: () => matching.fetchRecommendations(),
                  child: CustomScrollView(
                    controller: _scrollController,
                    physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics(),
                    ),
                    slivers: [
                      const SliverToBoxAdapter(
                        child: SizedBox(height: 8),
                      ),
                      SliverToBoxAdapter(
                        child: MatchFilterChips(
                          selected: _selectedFilter,
                          onSelected: (f) =>
                              setState(() => _selectedFilter = f),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: AnimatedOpacity(
                          opacity: matching.isRefreshing ? 1 : 0,
                          duration: const Duration(milliseconds: 220),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                minHeight: 2.5,
                                backgroundColor: p.surfaceSubtle,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  p.accent,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (matching.isInitialLoading)
                        const SliverToBoxAdapter(
                          child: HomeLoadingSkeleton(),
                        )
                      else if (filteredRecs.isEmpty)
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: EmptyStateView(
                                icon: Icons.auto_awesome_outlined,
                                title: allRecs.isEmpty
                                    ? context.l10n.t('No Matches Yet', 'មិនទាន់មានការងារសមស្រប')
                                    : context.l10n.t('No Jobs in This Filter', 'គ្មានការងារក្នុងតម្រងនេះ'),
                                message: allRecs.isEmpty
                                    ? context.l10n.t(
                                        'Add skills in your Profile so AI can match you with top jobs.',
                                        'បន្ថែមជំនាញក្នុងប្រវត្តិរូបរបស់អ្នក ដើម្បីឱ្យ AI ស្វែងរកការងារសមស្របបំផុត។',
                                      )
                                    : context.l10n.t(
                                        'Try switching back to All Matches.',
                                        'សូមប្តូរត្រឡប់ទៅ សមស្របទាំងអស់ វិញ។',
                                      ),
                                actionText: allRecs.isEmpty
                                    ? context.l10n.askAi
                                    : context.l10n.allMatches,
                                onAction: () {
                                  if (allRecs.isEmpty) {
                                    AiCareerChatSheet.show(context);
                                  } else {
                                    setState(
                                      () => _selectedFilter = 'All Matches',
                                    );
                                  }
                                },
                              ),
                            )
                          else
                            SliverPadding(
                              padding:
                                  const EdgeInsets.fromLTRB(20, 0, 20, 108),
                              sliver: SliverList.builder(
                                itemCount: filteredRecs.length,
                                itemBuilder: (context, index) {
                                  final rec = filteredRecs[index];
                                  final isSaved =
                                      bookmarks.isBookmarked(rec.job.id);
                                  return StaggeredEntrance(
                                    key: ValueKey(
                                      '${_selectedFilter}_${rec.job.id}',
                                    ),
                                    index: index,
                                    step: const Duration(milliseconds: 35),
                                    maxStaggered: 4,
                                    child: JobCard(
                                      job: rec.job,
                                      matchScore: rec.matchScore,
                                      matchedSkills: rec.matchedSkills,
                                      missingSkills: rec.missingSkills,
                                      isBookmarked: isSaved,
                                      onTap: () => Navigator.pushNamed(
                                        context,
                                        AppRouter.jobDetail,
                                        arguments: JobDetailArgs(
                                          job: rec.job,
                                          missingSkills: rec.missingSkills,
                                        ),
                                      ),
                                      onBookmarkToggle: () =>
                                          bookmarks.toggleBookmark(rec.job),
                                    ),
                                  );
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                    ScrollToTopButton(controller: _scrollController),
                    FloatingAiBubble(
                      hidden: _isChatOpen,
                      emotion: matching.isLoading
                          ? AiRobotEmotion.thinking
                          : AiRobotEmotion.happy,
                      onTap: (origin) => _openAiChat(origin: origin),
                    ),
                  ],
                ),
    );
  }
}
