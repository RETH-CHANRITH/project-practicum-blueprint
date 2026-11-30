import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../data/models/job_model.dart';
import '../../../shared/widgets/custom_button.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../../home/providers/jobs_provider.dart';
import '../widgets/job_meta_card.dart';

/// SCR-04: Job Detail Screen showing full specifications and external application link.
class JobDetailScreen extends StatefulWidget {
  final JobModel job;

  const JobDetailScreen({super.key, required this.job});

  @override
  State<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends State<JobDetailScreen> {
  JobModel? _fullJob;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _fullJob = widget.job;
    _fetchFullDetails();
  }

  Future<void> _fetchFullDetails() async {
    setState(() => _isLoading = true);
    final detail = await context.read<JobsProvider>().getJobDetail(widget.job.id);
    if (mounted && detail != null) {
      setState(() {
        _fullJob = detail;
        _isLoading = false;
      });
    } else if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _launchApplyUrl() async {
    final urlString = _fullJob?.applicationUrl ?? _fullJob?.sourceUrl ?? widget.job.sourceUrl;
    if (urlString.isEmpty) return;

    final uri = Uri.parse(urlString);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open external job link.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = _fullJob ?? widget.job;
    final bookmarks = context.watch<BookmarksProvider>();
    final isSaved = bookmarks.isBookmarked(job.id);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Job Details'),
        actions: [
          IconButton(
            icon: Icon(
              isSaved ? Icons.bookmark : Icons.bookmark_border,
              color: isSaved ? AppColors.primary : AppColors.textPrimary,
            ),
            onPressed: () => bookmarks.toggleBookmark(job),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Text(job.title, style: AppTextStyles.h1),
                  const SizedBox(height: 6),
                  Text(
                    '${job.company} • ${job.location}',
                    style: AppTextStyles.subtitle,
                  ),
                  const SizedBox(height: 16),

                  // Metadata Card
                  JobMetaCard(job: job),
                  const SizedBox(height: 24),

                  // Required Skills
                  if (job.skills.isNotEmpty) ...[
                    Text('Required Skills', style: AppTextStyles.h3),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: job.skills.map((s) {
                        return Chip(
                          label: Text(s, style: AppTextStyles.caption),
                          backgroundColor: AppColors.primaryLight,
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Description
                  Text('Job Description', style: AppTextStyles.h3),
                  const SizedBox(height: 10),
                  Text(
                    job.description ??
                        'No detailed description provided by the source listing.',
                    style: AppTextStyles.body,
                  ),
                  const SizedBox(height: 80), // spacing for bottom bar
                ],
              ),
            ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(16),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          child: CustomButton(
            text: 'Apply on ${job.source}',
            icon: Icons.open_in_new,
            onPressed: _launchApplyUrl,
          ),
        ),
      ),
    );
  }
}
