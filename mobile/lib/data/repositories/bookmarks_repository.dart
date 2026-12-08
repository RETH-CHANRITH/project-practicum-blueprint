import '../../core/network/api_client.dart';
import '../models/job_model.dart';

/// Repository managing saved jobs (bookmarks).
class BookmarksRepository {
  final ApiClient _apiClient;

  BookmarksRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  /// Retrieves list of jobs bookmarked by the current authenticated user.flutter
  Future<List<JobModel>> getBookmarks() async {
    final response = await _apiClient.get(
      '/saved-jobs',
      requiresAuth: true,
    );

    if (response is List) {
      return response
          .map((item) {
            final map = item as Map<String, dynamic>;
            if (map.containsKey('job')) {
              return JobModel.fromJson(map['job'] as Map<String, dynamic>);
            }
            return JobModel.fromJson(map);
          })
          .toList();
    }
    return [];
  }

  /// Saves a job for the current user.
  Future<void> saveJob(int jobId) async {
    await _apiClient.post(
      '/saved-jobs/$jobId',
      requiresAuth: true,
    );
  }

  /// Removes a bookmarked job.
  Future<void> removeJob(int jobId) async {
    await _apiClient.delete(
      '/saved-jobs/$jobId',
      requiresAuth: true,
    );
  }
}
