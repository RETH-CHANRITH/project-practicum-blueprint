import '../../core/network/api_client.dart';
import '../models/match_recommendation.dart';

/// Repository handling AI-powered recommendation queries.
class MatchingRepository {
  final ApiClient _apiClient;

  MatchingRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  /// Fetches strictly relevant personalized recommendations from FastAPI.
  /// Passing `min_score=1` excludes zero-skill and zero-overlap filler jobs so
  /// AI Recommendations only show vacancies that genuinely match the user's skills.
  Future<List<MatchRecommendation>> getRecommendations({
    double wSkill = 0.7,
    double wSemantic = 0.3,
    int minScore = 1,
    int limit = 60,
  }) async {
    final response = await _apiClient.get(
      '/recommendations',
      queryParameters: {
        'w_skill': wSkill,
        'w_semantic': wSemantic,
        'min_score': minScore,
      },
      requiresAuth: true,
    );

    if (response is List) {
      final parsed = response
          .map(
            (item) => MatchRecommendation.fromJson(item as Map<String, dynamic>),
          )
          .where((rec) => rec.matchedSkills.isNotEmpty)
          .toList();
      parsed.sort((a, b) => b.rankingScore.compareTo(a.rankingScore));
      return parsed.take(limit).toList();
    }
    return [];
  }
}
