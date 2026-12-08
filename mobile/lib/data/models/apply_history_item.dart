import 'package:intl/intl.dart';
import 'job_model.dart';

/// Immutable record of a job the candidate tapped "Apply Now" on,
/// including the exact application timestamp (date, year, and time).
class ApplyHistoryItem {
  final JobModel job;
  final DateTime appliedAt;

  const ApplyHistoryItem({
    required this.job,
    required this.appliedAt,
  });

  /// Human-readable timestamp with date, year, and time, e.g.:
  /// "Dec 8, 2026 • 03:50 AM"
  String get formattedDateTime =>
      DateFormat('MMM d, yyyy • hh:mm a').format(appliedAt.toLocal());

  factory ApplyHistoryItem.fromJson(Map<String, dynamic> json) {
    final parsedDate = DateTime.tryParse(json['applied_at']?.toString() ?? '') ??
        DateTime.now();
    return ApplyHistoryItem(
      job: JobModel.fromJson(json['job'] as Map<String, dynamic>? ?? {}),
      appliedAt: parsedDate,
    );
  }

  Map<String, dynamic> toJson() => {
        'job': job.toJson(),
        'applied_at': appliedAt.toIso8601String(),
      };
}
