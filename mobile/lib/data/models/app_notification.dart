import 'job_model.dart';

/// Categories of real-time notifications shown in JobMatch Cambodia.
enum AppNotificationType {
  applicationSubmitted,
  highMatchJob,
  system,
}

/// Immutable notification record persisted per-user and displayed in both
/// the live slide-down banner and the Notifications Center sheet.
class AppNotification {
  final String id;
  final AppNotificationType type;
  final String title;
  final String message;
  final String? companyName;
  final String? jobTitle;
  final int? matchPercent;
  final JobModel? job;
  final DateTime createdAt;
  final bool isRead;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    this.companyName,
    this.jobTitle,
    this.matchPercent,
    this.job,
    required this.createdAt,
    this.isRead = false,
  });

  AppNotification copyWith({bool? isRead}) {
    return AppNotification(
      id: id,
      type: type,
      title: title,
      message: message,
      companyName: companyName,
      jobTitle: jobTitle,
      matchPercent: matchPercent,
      job: job,
      createdAt: createdAt,
      isRead: isRead ?? this.isRead,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type.name,
      'title': title,
      'message': message,
      'company_name': companyName,
      'job_title': jobTitle,
      'match_percent': matchPercent,
      'job': job?.toJson(),
      'created_at': createdAt.toIso8601String(),
      'is_read': isRead,
    };
  }

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawType = (json['type'] ?? '').toString();
    final parsedType = AppNotificationType.values.firstWhere(
      (e) => e.name == rawType,
      orElse: () => AppNotificationType.system,
    );
    JobModel? parsedJob;
    if (json['job'] is Map<String, dynamic>) {
      try {
        parsedJob = JobModel.fromJson(json['job'] as Map<String, dynamic>);
      } catch (_) {}
    }
    return AppNotification(
      id: (json['id'] ?? '').toString(),
      type: parsedType,
      title: (json['title'] ?? '').toString(),
      message: (json['message'] ?? '').toString(),
      companyName: json['company_name']?.toString(),
      jobTitle: json['job_title']?.toString(),
      matchPercent: json['match_percent'] is int
          ? json['match_percent'] as int
          : int.tryParse('${json['match_percent'] ?? ''}'),
      job: parsedJob,
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
      isRead: json['is_read'] == true,
    );
  }
}
