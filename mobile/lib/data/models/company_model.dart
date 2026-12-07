/// Canonical employer model matching FastAPI CompanyDetailResponse.
class CompanyModel {
  final int id;
  final String name;
  final String? slug;
  final String? logoUrl;
  final String? websiteUrl;
  final String? industry;
  final String headquarters;
  final String? description;
  final bool isVerified;
  final int activeJobsCount;

  const CompanyModel({
    required this.id,
    required this.name,
    this.slug,
    this.logoUrl,
    this.websiteUrl,
    this.industry,
    this.headquarters = 'Phnom Penh',
    this.description,
    this.isVerified = false,
    this.activeJobsCount = 0,
  });

  factory CompanyModel.fromJson(Map<String, dynamic> json) {
    return CompanyModel(
      id: json['id'] as int? ?? 0,
      name: json['name'] as String? ?? 'Unknown Company',
      slug: json['slug'] as String?,
      logoUrl: json['logo_url'] as String?,
      websiteUrl: json['website_url'] as String?,
      industry: json['industry'] as String?,
      headquarters: (json['headquarters'] as String?)?.trim().isNotEmpty == true
          ? (json['headquarters'] as String).trim()
          : 'Phnom Penh',
      description: json['description'] as String?,
      isVerified: json['is_verified'] as bool? ?? false,
      activeJobsCount: (json['active_jobs_count'] as num?)?.toInt() ?? 0,
    );
  }
}
