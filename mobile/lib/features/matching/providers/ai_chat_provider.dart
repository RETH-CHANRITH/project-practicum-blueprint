import 'package:flutter/foundation.dart';
import '../../../data/models/apply_history_item.dart';
import '../../../data/models/chat_message_model.dart';
import '../../../data/models/chat_session_model.dart';
import '../../../data/models/job_model.dart';
import '../../../data/models/match_recommendation.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/services/chat_history_storage.dart';

/// Persistent per-user multi-session state management for the bilingual
/// JobMatch AI Career Agent. Every user's Chat History is stored separately
/// under `ai_chat_sessions_user_<userId>` and cleared from memory on sign-out.
class AiChatProvider extends ChangeNotifier {
  static const String _welcomeText =
      'Hi! I\'m your JobMatch AI Career Agent. Ask me in English or Khmer about your best matching jobs, skill gaps, or career advice.';

  final ChatRepository _chatRepository;
  final ChatHistoryStorage _historyStorage;

  late String _activeSessionId;
  final List<ChatMessage> _messages = [];
  final List<ChatSession> _sessions = [];
  int? _loadedUserId;
  Future<void>? _loadFuture;
  bool _isSending = false;

  AiChatProvider({
    ChatRepository? chatRepository,
    ChatHistoryStorage? historyStorage,
  })  : _chatRepository = chatRepository ?? ChatRepository(),
        _historyStorage = historyStorage ?? ChatHistoryStorage() {
    _resetActiveThread();
  }

  String get activeSessionId => _activeSessionId;
  List<ChatMessage> get messages => List.unmodifiable(_messages);
  List<ChatSession> get sessions => List.unmodifiable(_sessions);
  bool get isSending => _isSending;
  bool get hasUserMessages => _messages.any((m) => m.isUser);

  /// Loads persisted chat history strictly for [userId]. Safe to call repeatedly;
  /// concurrent callers await the in-flight load so past sessions are always
  /// hydrated before sending a message or starting a new chat.
  Future<void> loadForUser(int? userId) async {
    if (userId == null || userId <= 0) return;
    if (_loadedUserId == userId) {
      if (_loadFuture != null) {
        await _loadFuture;
      }
      return;
    }

    _loadedUserId = userId;
    _sessions.clear();
    _resetActiveThread();

    final future = () async {
      final loaded = await _historyStorage.loadSessions(userId);
      if (_loadedUserId != userId) return;
      _sessions
        ..clear()
        ..addAll(loaded);
      notifyListeners();
    }();
    _loadFuture = future;
    try {
      await future;
    } finally {
      if (identical(_loadFuture, future)) {
        _loadFuture = null;
      }
    }
  }

  /// Clears in-memory chat state on sign-out (stored per-user data remains safe
  /// on-device for when that user logs back in).
  void clearMemory() {
    _loadedUserId = null;
    _loadFuture = null;
    _sessions.clear();
    _resetActiveThread();
    notifyListeners();
  }

  /// Saves the current active chat (if it has at least 1 user message) and opens
  /// a brand-new clean thread.
  Future<void> startNewChat({int? userId}) async {
    if (_isSending) return;
    if (userId != null) await loadForUser(userId);
    await _persistActiveSessionIfNeeded(userId: userId);
    _resetActiveThread();
    notifyListeners();
  }

  /// Switches smoothly to a saved conversation from Chat History.
  Future<void> openSession(String sessionId, {int? userId}) async {
    if (_isSending) return;
    if (userId != null) await loadForUser(userId);
    if (sessionId == _activeSessionId) return;
    await _persistActiveSessionIfNeeded(userId: userId);

    final targetIndex = _sessions.indexWhere((s) => s.id == sessionId);
    if (targetIndex == -1) return;
    final target = _sessions[targetIndex];

    _activeSessionId = target.id;
    _messages
      ..clear()
      ..addAll(target.messages);
    notifyListeners();
  }

  /// Deletes a saved conversation from the current user's Chat History.
  Future<void> deleteSession(String sessionId, {int? userId}) async {
    final targetUserId = userId ?? _loadedUserId;
    if (targetUserId != null) await loadForUser(targetUserId);
    _sessions.removeWhere((s) => s.id == sessionId);
    if (_activeSessionId == sessionId) {
      _resetActiveThread();
    }
    notifyListeners();
    if (targetUserId != null) {
      await _historyStorage.saveSessions(targetUserId, _sessions);
    }
  }

  Future<void> sendMessage({
    required String text,
    int? userId,
    JobModel? focusJob,
    List<MatchRecommendation> availableRecommendations = const [],
    List<ApplyHistoryItem> appliedJobs = const [],
    String? bio,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _isSending) return;

    if (userId != null) {
      await loadForUser(userId);
    }

    final historyBefore = _messages
        .where((m) => m.text != _welcomeText)
        .toList();
    final pastSessionsForContext = _sessions
        .where((s) => s.id != _activeSessionId && s.userMessageCount > 0)
        .take(6)
        .toList();
    _messages.add(ChatMessage(role: 'user', text: trimmed));
    _isSending = true;
    notifyListeners();

    try {
      final reply = await _chatRepository.sendMessage(
        message: trimmed,
        jobId: focusJob?.id,
        history: historyBefore,
        pastSessions: pastSessionsForContext,
        appliedJobs: appliedJobs,
        bio: bio,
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
      await _persistActiveSessionIfNeeded(userId: userId);
      notifyListeners();
    }
  }

  void _resetActiveThread() {
    _activeSessionId = DateTime.now().microsecondsSinceEpoch.toString();
    _messages
      ..clear()
      ..add(
        ChatMessage(
          role: 'assistant',
          text: _welcomeText,
        ),
      );
  }

  Future<void> _persistActiveSessionIfNeeded({int? userId}) async {
    if (!hasUserMessages) return;
    final targetUserId = userId ?? _loadedUserId;
    final firstUserMsg = _messages.firstWhere(
      (m) => m.isUser,
      orElse: () => ChatMessage(role: 'user', text: 'Career Chat'),
    );
    final cleanTitle = firstUserMsg.text
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
    final title = cleanTitle.length > 52
        ? '${cleanTitle.substring(0, 52)}…'
        : (cleanTitle.isEmpty ? 'Career Chat' : cleanTitle);

    final updated = ChatSession(
      id: _activeSessionId,
      title: title,
      updatedAt: DateTime.now(),
      messages: List<ChatMessage>.from(_messages),
    );

    _sessions.removeWhere((s) => s.id == _activeSessionId);
    _sessions.insert(0, updated);
    if (targetUserId != null) {
      _loadedUserId = targetUserId;
      await _historyStorage.saveSessions(targetUserId, _sessions);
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
    _resetActiveThread();
    notifyListeners();
  }
}
