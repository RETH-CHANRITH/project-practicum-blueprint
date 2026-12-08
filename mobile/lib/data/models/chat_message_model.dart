import 'match_recommendation.dart';

/// Immutable chat message for the bilingual JobMatch AI Career Agent (EP-21).
class ChatMessage {
  final String role; // 'user' or 'assistant'
  final String text;
  final String? source; // 'gemini' or 'fallback'
  final String? model;
  final int? usedJobId;
  final List<MatchRecommendation> recommendedJobs;
  final DateTime timestamp;

  ChatMessage({
    required this.role,
    required this.text,
    this.source,
    this.model,
    this.usedJobId,
    this.recommendedJobs = const [],
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  bool get isUser => role == 'user';

  ChatMessage copyWith({
    List<MatchRecommendation>? recommendedJobs,
  }) {
    return ChatMessage(
      role: role,
      text: text,
      source: source,
      model: model,
      usedJobId: usedJobId,
      recommendedJobs: recommendedJobs ?? this.recommendedJobs,
      timestamp: timestamp,
    );
  }

  Map<String, dynamic> toHistoryTurn() => {
        'role': role,
        'content': text,
      };
}
