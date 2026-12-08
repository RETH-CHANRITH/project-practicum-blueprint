import '../../core/network/api_client.dart';
import '../models/company_model.dart';
import '../models/job_model.dart';

/// Repository fetching canonical employer profiles and their live open jobs.
class CompaniesRepository {
  final ApiClient _apiClient;

  CompaniesRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  Future<List<CompanyModel>> getCompanies({
    String? query,
    int limit = 100,
    int offset = 0,
  }) async {
    final response = await _apiClient.get(
      '/companies',
      queryParameters: {
        if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
        'limit': limit.clamp(1, 100),
        'offset': offset,
      },
      requiresAuth: false,
    );
    final raw = response as List<dynamic>? ?? const [];
    return raw
        .map((e) => CompanyModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Fetches canonical companies that currently have at least one active scraped job,
  /// sorted by active job count descending so top hiring companies appear first.
  Future<List<CompanyModel>> getActiveCompanies({int maxPages = 3}) async {
    final collected = <CompanyModel>[];
    for (int page = 0; page < maxPages; page++) {
      final batch = await getCompanies(limit: 100, offset: page * 100);
      collected.addAll(batch);
      if (batch.length < 100) break;
    }
    final active = collected
        .where((c) => c.activeJobsCount > 0 && c.name.trim().isNotEmpty)
        .toList();
    active.sort((a, b) {
      final cmp = b.activeJobsCount.compareTo(a.activeJobsCount);
      return cmp != 0 ? cmp : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return active;
  }

  Future<CompanyModel> getCompany(int companyId) async {
    final response = await _apiClient.get(
      '/companies/$companyId',
      requiresAuth: false,
    );
    return CompanyModel.fromJson(response as Map<String, dynamic>);
  }

  Future<List<JobModel>> getCompanyJobs(int companyId, {int limit = 30}) async {
    final response = await _apiClient.get(
      '/companies/$companyId/jobs',
      queryParameters: {'limit': limit},
      requiresAuth: false,
    );
    final raw = response as List<dynamic>? ?? const [];
    return raw
        .map((e) => JobModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
