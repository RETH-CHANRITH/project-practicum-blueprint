import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/scroll_to_top_button.dart';
import '../../auth/providers/auth_provider.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../providers/matching_provider.dart';
import '../widgets/match_breakdown_card.dart';

/// SCR-05: AI Recommendations & Skill Match Breakdown Screen.
class MatchingScreen extends StatefulWidget {
  const MatchingScreen({super.key});

  @override
  State<MatchingScreen> createState() => _MatchingScreenState();
}

class _MatchingScreenState extends State<MatchingScreen> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthProvider>();
      if (auth.isAuthenticated) {
        context.read<MatchingProvider>().fetchRecommendations();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final matching = context.watch<MatchingProvider>();
    final bookmarks = context.watch<BookmarksProvider>();

    if (!auth.isAuthenticated) {
      return Scaffold(
        appBar: AppBar(title: const Text('AI Matching')),
        body: EmptyStateView(
          icon: Icons.lock_outline,
          title: 'Sign In Required',
          message: 'Sign in to let AI match your profile and skills with vacancies.',
          actionText: 'Sign In',
          onAction: () => Navigator.pushNamed(context, AppRouter.login),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('AI Recommendations', style: AppTextStyles.h2),
      ),
      body: matching.isLoading
          ? const Center(child: CircularProgressIndicator())
          : matching.errorMessage != null
              ? EmptyStateView(
                  icon: Icons.error_outline,
                  title: 'Recommendation Error',
                  message: matching.errorMessage!,
                  actionText: 'Retry',
                  onAction: () => matching.fetchRecommendations(),
                )
              : matching.recommendations.isEmpty
                  ? const EmptyStateView(
                      icon: Icons.auto_awesome,
                      title: 'No Matches Yet',
                      message: 'Add more skills in your Profile to get personalized job recommendations.',
                    )
                  : Stack(
                      children: [
                        RefreshIndicator(
                          onRefresh: () => matching.fetchRecommendations(),
                          child: ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 108),
                            itemCount: matching.recommendations.length,
                            itemBuilder: (context, index) {
                              final rec = matching.recommendations[index];
                              final isSaved = bookmarks.isBookmarked(rec.job.id);

                              return MatchBreakdownCard(
                                recommendation: rec,
                                isBookmarked: isSaved,
                                onTap: () {
                                  Navigator.pushNamed(
                                    context,
                                    AppRouter.jobDetail,
                                    arguments: rec.job,
                                  );
                                },
                                onBookmarkToggle: () {
                                  bookmarks.toggleBookmark(rec.job);
                                },
                              );
                            },
                          ),
                        ),
                        ScrollToTopButton(controller: _scrollController),
                      ],
                    ),
    );
  }
}
