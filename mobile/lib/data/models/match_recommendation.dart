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
    final skillCov =
        (json['required_skill_coverage'] as num?)?.toDouble() ?? 0.0;
    final semanticSim =
        (json['semantic_similarity'] as num?)?.toDouble() ?? 0.0;
    final ranking = (json['ranking_score'] as num?)?.toDouble() ?? 0.0;

    final matchedSkills = (json['matched_skills'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];
    final missingSkills = (json['missing_skills'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];
    final hasRequiredSkills =
        matchedSkills.isNotEmpty || missingSkills.isNotEmpty;

    final rawMatchScore = (json['match_score'] as num?)?.toDouble();
    final int computedScore;
    if (!hasRequiredSkills) {
      // Zero-skill jobs only have compressed (cosine + 1) / 2 semantic score
      // (~0.50 = unrelated, ~0.70 = weak text overlap). Never inflate them to
      // a 70% green match; scale honest positive cosine by semantic weight.
      final rawCosine = ((semanticSim - 0.5) * 2.0).clamp(0.0, 1.0);
      computedScore = (rawCosine * 0.30 * 100).round();
    } else if (ranking > 0.0) {
      computedScore =
          ranking <= 1.0 ? (ranking * 100).round() : ranking.round();
    } else if (rawMatchScore != null && rawMatchScore > 0.0) {
      computedScore = rawMatchScore <= 1.0
          ? (rawMatchScore * 100).round()
          : rawMatchScore.round();
    } else if (semanticSim > 0.0 || skillCov > 0.0) {
      final blended = (skillCov * 0.7) + (semanticSim * 0.3);
      computedScore =
          blended <= 1.0 ? (blended * 100).round() : blended.round();
    } else {
      computedScore = 0;
    }

    return MatchRecommendation(
      job: JobModel.fromJson(json['job'] as Map<String, dynamic>? ?? {}),
      requiredSkillCoverage: skillCov,
      semanticSimilarity: semanticSim,
      rankingScore: ranking,
      matchedSkills: matchedSkills,
      missingSkills: missingSkills,
      matchScore: computedScore.clamp(0, 100),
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
