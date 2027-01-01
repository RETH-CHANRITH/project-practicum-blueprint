import 'package:flutter_test/flutter_test.dart';
import 'package:jobmatch_app/data/models/apply_history_item.dart';
import 'package:jobmatch_app/data/models/chat_message_model.dart';
import 'package:jobmatch_app/data/models/chat_session_model.dart';
import 'package:jobmatch_app/data/repositories/chat_repository.dart';
import 'package:jobmatch_app/data/services/chat_history_storage.dart';
import 'package:jobmatch_app/features/matching/providers/ai_chat_provider.dart';

class _InMemoryChatHistoryStorage extends ChatHistoryStorage {
  final Map<int, List<ChatSession>> store = {};

  @override
  Future<List<ChatSession>> loadSessions(int userId) async {
    return List<ChatSession>.from(store[userId] ?? const []);
  }

  @override
  Future<void> saveSessions(int userId, List<ChatSession> sessions) async {
    store[userId] = List<ChatSession>.from(sessions);
  }
}

class _CapturingChatRepository extends ChatRepository {
  List<ChatMessage> lastHistory = const [];
  List<ChatSession> lastPastSessions = const [];

  @override
  Future<ChatMessage> sendMessage({
    required String message,
    int? jobId,
    List<ChatMessage> history = const [],
    List<ChatSession> pastSessions = const [],
    List<ApplyHistoryItem> appliedJobs = const [],
    String? bio,
  }) async {
    lastHistory = List<ChatMessage>.from(history);
    lastPastSessions = List<ChatSession>.from(pastSessions);
    return ChatMessage(
      role: 'assistant',
      text: 'Ack: $message',
      source: 'gemini',
    );
  }
}

void main() {
  test('AiChatProvider passes saved past sessions strictly per userId', () async {
    final storage = _InMemoryChatHistoryStorage();
    final repo = _CapturingChatRepository();
    final provider = AiChatProvider(
      chatRepository: repo,
      historyStorage: storage,
    );

    // User 10 chats in Session 1
    await provider.sendMessage(
      text: 'I am preparing for Flutter internship at ABA Bank',
      userId: 10,
    );
    expect(provider.sessions.length, 1);

    // User 10 starts a brand-new chat and asks about past conversation
    await provider.startNewChat(userId: 10);
    await provider.sendMessage(
      text: 'What did we discuss in my earlier chat?',
      userId: 10,
    );

    expect(repo.lastHistory, isEmpty); // Welcome message excluded
    expect(repo.lastPastSessions.length, 1);
    expect(
      repo.lastPastSessions.first.title,
      contains('Flutter internship'),
    );

    // Switching to User 20 must NEVER send User 10's chat history
    provider.clearMemory();
    await provider.sendMessage(
      text: 'What did we discuss before?',
      userId: 20,
    );
    expect(repo.lastPastSessions, isEmpty);

    // Concurrent loadForUser + immediate sendMessage waits for history hydration
    final provider2 = AiChatProvider(
      chatRepository: repo,
      historyStorage: storage,
    );
    final loadFuture = provider2.loadForUser(10);
    await provider2.sendMessage(
      text: 'Summarize my earlier chats',
      userId: 10,
    );
    await loadFuture;
    expect(repo.lastPastSessions.length, 2);
  });
}
