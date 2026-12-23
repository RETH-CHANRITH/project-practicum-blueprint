import '../../core/network/api_client.dart';
import '../models/job_model.dart';

/// Repository handling job listing, search filtering, and vacancy details.
class JobsRepository {
  final ApiClient _apiClient;

  JobsRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  /// Fetches paginated jobs with optional keyword and metadata filters.
  Future<({List<JobModel> jobs, int total})> getJobs({
    String? keyword,
    String? source,
    String? location,
    String? category,
    String? level,
    String? type,
    String? workArrangement,
    int page = 1,
    int pageSize = 20,
  }) async {
    final skip = (page > 1 ? (page - 1) : 0) * pageSize;
    final query = <String, dynamic>{
      if (keyword != null && keyword.trim().isNotEmpty) 'search': keyword.trim(),
      if (source != null && source.isNotEmpty && source != 'All') 'source': source,
      if (location != null && location.isNotEmpty && location != 'All') 'location': location,
      if (category != null && category.isNotEmpty && category != 'All') 'job_category': category,
      if (level != null && level.isNotEmpty && level != 'All') 'experience_level': level,
      if (type != null && type.isNotEmpty && type != 'All') 'job_type': type,
      if (workArrangement != null && workArrangement.isNotEmpty && workArrangement != 'All')
        'work_arrangement': workArrangement,
      'skip': skip,
      'limit': pageSize,
    };

    final response = await _apiClient.get(
      '/jobs',
      queryParameters: query,
      requiresAuth: false,
    );

    final data = response as Map<String, dynamic>;
    final total = data['total'] as int? ?? 0;
    final rawJobs = data['jobs'] as List<dynamic>? ?? [];

    final jobs = rawJobs
        .map((j) => JobModel.fromJson(j as Map<String, dynamic>))
        .toList();

    return (jobs: jobs, total: total);
  }

  /// Fetches single job vacancy details including rich description.
  Future<JobModel> getJobDetail(int id) async {
    final response = await _apiClient.get(
      '/jobs/$id',
      requiresAuth: false,
    );
    return JobModel.fromJson(response as Map<String, dynamic>);
  }
}
