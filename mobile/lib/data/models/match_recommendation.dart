import 'job_model.dart';

/// Recommendation item representing FastAPI RecommendationItemResponse schema.
class MatchRecommendation {
  final JobModel job;
  final double requiredSkillCoverage;
  final double semanticSimilarity;
  final double rankingScore;
  final List<String> matchedSkills;
  final List<String> missingSkills;
  final int matchScore; // 0 - 100

  MatchRecommendation({
    required this.job,
    required this.requiredSkillCoverage,
    required this.semanticSimilarity,
    required this.rankingScore,
    this.matchedSkills = const [],
    this.missingSkills = const [],
    required this.matchScore,
  });

  factory MatchRecommendation.fromJson(Map<String, dynamic> json) {
    return MatchRecommendation(
      job: JobModel.fromJson(json['job'] as Map<String, dynamic>? ?? {}),
      requiredSkillCoverage:
          (json['required_skill_coverage'] as num?)?.toDouble() ?? 0.0,
      semanticSimilarity:
          (json['semantic_similarity'] as num?)?.toDouble() ?? 0.0,
      rankingScore: (json['ranking_score'] as num?)?.toDouble() ?? 0.0,
      matchedSkills: (json['matched_skills'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      missingSkills: (json['missing_skills'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      matchScore: (json['match_score'] as num?)?.toInt() ??
          (((json['required_skill_coverage'] as num?)?.toDouble() ?? 0.0) * 100)
              .toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'job': job.toJson(),
        'required_skill_coverage': requiredSkillCoverage,
        'semantic_similarity': semanticSimilarity,
        'ranking_score': rankingScore,
        'matched_skills': matchedSkills,
        'missing_skills': missingSkills,
        'match_score': matchScore,
      };

  /// Match rating level for badge color styling.
  MatchTier get tier {
    if (matchScore >= 70) return MatchTier.high;
    if (matchScore >= 40) return MatchTier.medium;
    return MatchTier.low;
  }
}

enum MatchTier {
  high, // >= 70% -> Green
  medium, // 40-69% -> Amber
  low, // < 40% -> Red
}
