import 'package:flutter/foundation.dart';
import '../../../data/models/chat_message_model.dart';
import '../../../data/models/job_model.dart';
import '../../../data/models/match_recommendation.dart';
import '../../../data/repositories/chat_repository.dart';

/// Persistent state management for the bilingual JobMatch AI Career Agent chat.
/// Keeps conversation history alive across open/close transitions.
class AiChatProvider extends ChangeNotifier {
  final ChatRepository _chatRepository;

  final List<ChatMessage> _messages = [
    ChatMessage(
      role: 'assistant',
      text:
          'Hi! I\'m your JobMatch AI Career Agent. Ask me in English or Khmer about your best matching jobs, skill gaps, or career advice.',
    ),
  ];

  bool _isSending = false;

  AiChatProvider({ChatRepository? chatRepository})
      : _chatRepository = chatRepository ?? ChatRepository();

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  bool get isSending => _isSending;

  Future<void> sendMessage({
    required String text,
    JobModel? focusJob,
    List<MatchRecommendation> availableRecommendations = const [],
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _isSending) return;

    final historyBefore = List<ChatMessage>.from(_messages);
    _messages.add(ChatMessage(role: 'user', text: trimmed));
    _isSending = true;
    notifyListeners();

    try {
      final reply = await _chatRepository.sendMessage(
        message: trimmed,
        jobId: focusJob?.id,
        history: historyBefore,
      );

      final attachedJobs = _selectCardsForReply(
        query: trimmed,
        replyText: reply.text,
        focusJob: focusJob,
        availableRecommendations: availableRecommendations,
      );

      _messages.add(reply.copyWith(recommendedJobs: attachedJobs));
    } catch (_) {
      _messages.add(
        ChatMessage(
          role: 'assistant',
          text:
              'Sorry, I couldn\'t reach the AI Career Agent right now. Please check your connection and try again.',
        ),
      );
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }

  /// Picks up to 3 relevant JobCards to display interactively inside the chat
  /// whenever the user asks about jobs or the AI mentions specific openings.
  List<MatchRecommendation> _selectCardsForReply({
    required String query,
    required String replyText,
    required JobModel? focusJob,
    required List<MatchRecommendation> availableRecommendations,
  }) {
    if (availableRecommendations.isEmpty && focusJob == null) return const [];

    final q = query.toLowerCase();
    final r = replyText.toLowerCase();

    // 1. Check if the AI reply explicitly named any recommended job titles
    final mentioned = <MatchRecommendation>[];
    for (final rec in availableRecommendations) {
      final title = rec.job.title.trim().toLowerCase();
      if (title.length >= 4 && r.contains(title)) {
        mentioned.add(rec);
        if (mentioned.length >= 3) break;
      }
    }
    if (mentioned.isNotEmpty) return mentioned;

    // 2. If user asked about internships, return top 3 matching internships
    if (q.contains('intern') ||
        q.contains('កម្មសិក្សា') ||
        q.contains('ហាត់ការ')) {
      final interns = availableRecommendations.where((rec) {
        final t = rec.job.title.toLowerCase();
        final l = rec.job.experienceLevel.toLowerCase();
        final jt = rec.job.jobType.toLowerCase();
        return t.contains('intern') ||
            l.contains('intern') ||
            jt.contains('intern');
      }).take(3).toList();
      if (interns.isNotEmpty) return interns;
    }

    // 3. If user asked for job recommendations / best fit, show top 3 matches
    final asksForJobs = q.contains('job') ||
        q.contains('fit') ||
        q.contains('match') ||
        q.contains('recommend') ||
        q.contains('role') ||
        q.contains('work') ||
        q.contains('ការងារ') ||
        q.contains('ណែនាំ');
    if (asksForJobs && availableRecommendations.isNotEmpty) {
      return availableRecommendations.take(3).toList();
    }

    return const [];
  }

  void clearConversation() {
    _messages
      ..clear()
      ..add(
        ChatMessage(
          role: 'assistant',
          text:
              'Hi! I\'m your JobMatch AI Career Agent. Ask me in English or Khmer about your best matching jobs, skill gaps, or career advice.',
        ),
      );
    notifyListeners();
  }
}
