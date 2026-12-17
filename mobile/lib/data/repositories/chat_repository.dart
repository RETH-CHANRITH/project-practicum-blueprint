import '../../core/network/api_client.dart';
import '../models/apply_history_item.dart';
import '../models/chat_message_model.dart';

/// Repository communicating with FastAPI EP-21 POST /api/v1/chat.
class ChatRepository {
  final ApiClient _apiClient;

  ChatRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  Future<ChatMessage> sendMessage({
    required String message,
    int? jobId,
    List<ChatMessage> history = const [],
    List<ApplyHistoryItem> appliedJobs = const [],
    String? bio,
  }) async {
    final recentHistory = history
        .where((m) => m.text.trim().isNotEmpty)
        .toList();
    final trimmedHistory = recentHistory.length > 8
        ? recentHistory.sublist(recentHistory.length - 8)
        : recentHistory;
    final cleanBio = bio?.trim();
    final safeBio = cleanBio != null && cleanBio.isNotEmpty
        ? (cleanBio.length > 280 ? cleanBio.substring(0, 280) : cleanBio)
        : null;

    String clampStr(String value, int maxLen) {
      final s = value.trim();
      return s.length > maxLen ? s.substring(0, maxLen) : s;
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
