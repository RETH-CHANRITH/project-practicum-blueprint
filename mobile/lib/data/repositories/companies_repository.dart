import '../../core/network/api_client.dart';
import '../models/company_model.dart';
import '../models/job_model.dart';

/// Repository fetching canonical employer profiles and their live open jobs.
class CompaniesRepository {
  final ApiClient _apiClient;

  CompaniesRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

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
