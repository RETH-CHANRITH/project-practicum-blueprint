import '../../core/network/api_client.dart';
import '../models/apply_history_item.dart';
import '../models/chat_message_model.dart';
import '../models/chat_session_model.dart';

/// Repository communicating with FastAPI EP-21 POST /api/v1/chat.
class ChatRepository {
  final ApiClient _apiClient;

  ChatRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  Future<ChatMessage> sendMessage({
    required String message,
    int? jobId,
    List<ChatMessage> history = const [],
    List<ChatSession> pastSessions = const [],
    List<ApplyHistoryItem> appliedJobs = const [],
    String? bio,
  }) async {
    bool isNoiseTurn(String raw) {
      final t = raw.trim();
      return t.isEmpty ||
          t.startsWith("Hi! I'm your JobMatch AI Career Agent.") ||
          t.startsWith("Sorry, I couldn't reach the AI Career Agent right now.");
    }

    final recentHistory = history
        .where((m) => !isNoiseTurn(m.text))
        .toList();
    final trimmedHistory = recentHistory.length > 10
        ? recentHistory.sublist(recentHistory.length - 10)
        : recentHistory;
    final cleanBio = bio?.trim();
    final safeBio = cleanBio != null && cleanBio.isNotEmpty
        ? (cleanBio.length > 280 ? cleanBio.substring(0, 280) : cleanBio)
        : null;

    String clampStr(String value, int maxLen) {
      final s = value.trim();
      return s.length > maxLen ? s.substring(0, maxLen) : s;
    }

    final safePastSessions = <Map<String, dynamic>>[];
    for (final session in pastSessions.take(6)) {
      final snippetParts = <String>[];
      final turns = session.messages
          .where((m) => !isNoiseTurn(m.text))
          .toList();
      final recentTurns =
          turns.length > 4 ? turns.sublist(turns.length - 4) : turns;
      for (final turn in recentTurns) {
        final prefix = turn.isUser ? 'User' : 'AI';
        final clean = turn.text.trim().replaceAll(RegExp(r'\s+'), ' ');
        snippetParts.add('$prefix: ${clampStr(clean, 170)}');
      }
      if (snippetParts.isEmpty) continue;
      final summary = clampStr(snippetParts.join(' | '), 750);
      final dt = session.updatedAt;
      final when =
          '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      safePastSessions.add({
        'title': clampStr(
          session.title.trim().isEmpty ? 'Career Chat' : session.title,
          140,
        ),
        'updated_at': when,
        'summary': summary,
      });
    }

    final safeAppliedJobs = appliedJobs
        .where((item) => item.job.title.trim().isNotEmpty)
        .take(15)
        .map((item) => {
              'job_id': item.job.id,
              'title': clampStr(item.job.title, 180),
              'company': clampStr(item.job.company, 140),
              'location': clampStr(item.job.location, 100),
              'applied_at': clampStr(item.formattedDateTime, 60),
            })
        .toList();

    final response = await _apiClient.post(
      '/chat',
      body: {
        'message': message.trim(),
        'job_id': ?jobId,
        'history': trimmedHistory.map((m) {
          final txt = m.text.trim();
          return {
            'role': m.role,
            'content': txt.length > 1500 ? txt.substring(0, 1500) : txt,
          };
        }).toList(),
        if (safePastSessions.isNotEmpty) 'past_sessions': safePastSessions,
        if (safeAppliedJobs.isNotEmpty) 'applied_jobs': safeAppliedJobs,
        'bio': ?safeBio,
      },
      requiresAuth: true,
    );

    final data = response as Map<String, dynamic>;
    return ChatMessage(
      role: 'assistant',
      text: (data['reply'] as String?)?.trim() ??
          'I could not generate a response right now. Please try again.',
      source: data['source'] as String?,
      model: data['model'] as String?,
      usedJobId: (data['used_job_id'] as num?)?.toInt(),
    );
  }
}
