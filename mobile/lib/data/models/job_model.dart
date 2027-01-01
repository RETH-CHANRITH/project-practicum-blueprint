/// Job vacancy model representing FastAPI JobItemResponse and JobDetailResponse schemas.
class JobModel {
  final int id;
  final int? sourceId;
  final int? companyId;
  final String title;
  final String company;
  final String location;
  final String? normalizedLocation;
  final String experienceLevel;
  final String jobType;
  final int openings;
  final double? salaryMin;
  final double? salaryMax;
  final String salaryCurrency;
  final String? salaryPeriod;
  final bool isNegotiable;
  final String? workArrangement;
  final String? jobCategory;
  final String? jobSubcategory;
  final String? jobLevel;
  final String status;
  final String? applicationUrl;
  final String? companyUrl;
  final String? companyLogoUrl;
  final String? applyEmail;
  final String? applyPhone;
  final String? applyTelegram;
  final String source;
  final String sourceUrl;
  final String? postedAt;
  final String? deadline;
  final List<String> skills;
  final String? description;
  final String? createdAt;

  JobModel({
    required this.id,
    this.sourceId,
    this.companyId,
    required this.title,
    required this.company,
    required this.location,
    this.normalizedLocation,
    required this.experienceLevel,
    required this.jobType,
    this.openings = 1,
    this.salaryMin,
    this.salaryMax,
    this.salaryCurrency = 'USD',
    this.salaryPeriod = 'monthly',
    this.isNegotiable = false,
    this.workArrangement,
    this.jobCategory,
    this.jobSubcategory,
    this.jobLevel,
    this.status = 'active',
    this.applicationUrl,
    this.companyUrl,
    this.companyLogoUrl,
    this.applyEmail,
    this.applyPhone,
    this.applyTelegram,
    required this.source,
    required this.sourceUrl,
    this.postedAt,
    this.deadline,
    this.skills = const [],
    this.description,
    this.createdAt,
  });

  factory JobModel.fromJson(Map<String, dynamic> json) {
    return JobModel(
      id: json['id'] as int? ?? 0,
      sourceId: json['source_id'] as int?,
      companyId: json['company_id'] as int?,
      title: json['title'] as String? ?? 'Untitled Position',
      company: json['company'] as String? ?? 'Confidential',
      location: json['location'] as String? ?? 'Phnom Penh',
      normalizedLocation: json['normalized_location'] as String?,
      experienceLevel: json['experience_level'] as String? ?? 'Any',
      jobType: json['job_type'] as String? ?? 'Full-time',
      openings: (json['openings'] as num?)?.toInt() ?? 1,
      salaryMin: (json['salary_min'] as num?)?.toDouble(),
      salaryMax: (json['salary_max'] as num?)?.toDouble(),
      salaryCurrency: json['salary_currency'] as String? ?? 'USD',
      salaryPeriod: json['salary_period'] as String? ?? 'monthly',
      isNegotiable: json['is_negotiable'] as bool? ?? false,
      workArrangement: json['work_arrangement'] as String?,
      jobCategory: json['job_category'] as String?,
      jobSubcategory: json['job_subcategory'] as String?,
      jobLevel: json['job_level'] as String?,
      status: json['status'] as String? ?? 'active',
      applicationUrl: json['application_url'] as String?,
      companyUrl: json['company_url'] as String?,
      companyLogoUrl: json['company_logo_url'] as String?,
      applyEmail: json['apply_email'] as String?,
      applyPhone: json['apply_phone'] as String?,
      applyTelegram: json['apply_telegram'] as String?,
      source: json['source'] as String? ?? 'JobMatch',
      sourceUrl: json['source_url'] as String? ?? '',
      postedAt: json['posted_at']?.toString(),
      deadline: json['deadline']?.toString(),
      skills:
          (json['skills'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      description: json['description'] as String?,
      createdAt: json['created_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'source_id': sourceId,
    'company_id': companyId,
    'title': title,
    'company': company,
    'location': location,
    'normalized_location': normalizedLocation,
    'experience_level': experienceLevel,
    'job_type': jobType,
    'openings': openings,
    'salary_min': salaryMin,
    'salary_max': salaryMax,
    'salary_currency': salaryCurrency,
    'salary_period': salaryPeriod,
    'is_negotiable': isNegotiable,
    'work_arrangement': workArrangement,
    'job_category': jobCategory,
    'job_subcategory': jobSubcategory,
    'job_level': jobLevel,
    'status': status,
    'application_url': applicationUrl,
    'company_url': companyUrl,
    'company_logo_url': companyLogoUrl,
    'apply_email': applyEmail,
    'apply_phone': applyPhone,
    'apply_telegram': applyTelegram,
    'source': source,
    'source_url': sourceUrl,
    'posted_at': postedAt,
    'deadline': deadline,
    'skills': skills,
    'description': description,
    'created_at': createdAt,
  };

  /// User-friendly formatted salary text.
  String get formattedSalary {
    if (isNegotiable && salaryMin == null && salaryMax == null) {
      return 'Negotiable';
    }
    final currency = salaryCurrency == 'USD' ? '\$' : '$salaryCurrency ';
    if (salaryMin != null && salaryMax != null) {
      return '$currency${salaryMin!.toInt()} - $currency${salaryMax!.toInt()}';
    } else if (salaryMin != null) {
      return 'From $currency${salaryMin!.toInt()}';
    } else if (salaryMax != null) {
      return 'Up to $currency${salaryMax!.toInt()}';
    }
    return 'Negotiable';
  }
}
