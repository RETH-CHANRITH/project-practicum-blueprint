import 'dart:math' as math;
import '../models/job_model.dart';

/// Smart feed ordering for pull-to-refresh:
/// 1. Any brand-new jobs (not previously shown) are pinned to the very top.
/// 2. Remaining jobs are rotated/shuffled so pulling to refresh always reveals
///    fresh, different vacancies instead of freezing on the same top cards.
class JobFeedRotator {
  JobFeedRotator._();

  static final math.Random _rng = math.Random();

  /// Computes a rotated page number (1..maxPages) to sample fresh jobs from
  /// across the live catalog on repeated pull-to-refresh gestures.
  static int nextRotatedPage({
    required int refreshCount,
    required int totalJobs,
    required int pageSize,
    int maxSamplePages = 6,
  }) {
    if (totalJobs <= pageSize || pageSize <= 0) return 1;
    final availablePages =
        math.min(maxSamplePages, (totalJobs / pageSize).ceil());
    if (availablePages <= 1) return 1;
    // Cycle through pages 2..availablePages (then back to 1) so every refresh
    // brings genuinely different vacancies while page 1 is also checked for new ones.
    return (refreshCount % availablePages) + 1;
  }

  /// Merges [latestPageJobs] (page 1 for brand-new detection) with optional
  /// [rotatedPageJobs] (a fresh slice from another page) against [previousJobs].
  /// Always deduplicates by `job.id`.
  static List<JobModel> buildRefreshedFeed({
    required List<JobModel> previousJobs,
    required List<JobModel> latestPageJobs,
    List<JobModel> rotatedPageJobs = const [],
  }) {
    final prevIds = previousJobs.map((j) => j.id).toSet();
    final prevTopIds = previousJobs.take(5).map((j) => j.id).toSet();

    // 1. Brand-new jobs from page 1 that were not in the previous feed
    final brandNew = <JobModel>[];
    final seenIds = <int>{};
    for (final job in latestPageJobs) {
      if (!prevIds.contains(job.id) && seenIds.add(job.id)) {
        brandNew.add(job);
      }
    }

    // 2. Fresh jobs from the rotated page (not previously at the top)
    final freshRotated = <JobModel>[];
    for (final job in rotatedPageJobs) {
      if (seenIds.add(job.id)) {
        freshRotated.add(job);
      }
    }
    freshRotated.shuffle(_rng);

    // 3. Remaining jobs from page 1, putting previously-top cards after others
    final otherLatest = <JobModel>[];
    final previousTop = <JobModel>[];
    for (final job in latestPageJobs) {
      if (!seenIds.add(job.id)) continue;
      if (prevTopIds.contains(job.id)) {
        previousTop.add(job);
      } else {
        otherLatest.add(job);
      }
    }
    otherLatest.shuffle(_rng);
    previousTop.shuffle(_rng);

    return [
      ...brandNew,
      ...freshRotated,
      ...otherLatest,
      ...previousTop,
    ];
  }
}
