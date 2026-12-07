import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/job_card.dart';
import '../../../shared/widgets/scroll_to_top_button.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/bookmarks_provider.dart';

/// SCR-06: Saved Bookmarks Screen.
class BookmarksScreen extends StatefulWidget {
  const BookmarksScreen({super.key});

  @override
  State<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends State<BookmarksScreen> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthProvider>();
      if (auth.isAuthenticated) {
        context.read<BookmarksProvider>().fetchBookmarks();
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
    final bookmarks = context.watch<BookmarksProvider>();

    if (!auth.isAuthenticated) {
      return Scaffold(
        appBar: AppBar(title: const Text('Saved Jobs')),
        body: EmptyStateView(
          icon: Icons.favorite_border_rounded,
          title: 'Sign In to Save Jobs',
          message: 'Saved jobs will be synchronized with your account across devices.',
          actionText: 'Sign In',
          onAction: () => Navigator.pushNamed(context, AppRouter.login),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Saved Jobs', style: AppTextStyles.h2),
      ),
      body: bookmarks.isLoading
          ? const Center(child: CircularProgressIndicator())
          : bookmarks.bookmarks.isEmpty
              ? EmptyStateView(
                  icon: Icons.favorite_border_rounded,
                  title: 'No Saved Jobs',
                  message: 'When you find jobs you are interested in, bookmark them to view here.',
                  actionText: 'Browse Jobs',
                  onAction: () {
                    // Navigate to Home tab
                  },
                )
              : Stack(
                  children: [
                    RefreshIndicator(
                      onRefresh: () => bookmarks.fetchBookmarks(),
                      child: ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 108),
                        itemCount: bookmarks.bookmarks.length,
                        itemBuilder: (context, index) {
                          final job = bookmarks.bookmarks[index];
                          return JobCard(
                            job: job,
                            isBookmarked: true,
                            onTap: () {
                              Navigator.pushNamed(
                                context,
                                AppRouter.jobDetail,
                                arguments: job,
                              );
                            },
                            onBookmarkToggle: () {
                              bookmarks.toggleBookmark(job);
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
