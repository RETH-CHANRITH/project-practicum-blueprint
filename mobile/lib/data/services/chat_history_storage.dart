import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/chat_session_model.dart';

/// Persists AI Career Agent chat sessions locally on-device strictly per user ID
/// (`ai_chat_sessions_user_<userId>`) so each account has its own private history
/// that survives app restarts and never leaks across different accounts.
class ChatHistoryStorage {
  static const int _maxSessions = 25;

  final FlutterSecureStorage _storage;

  ChatHistoryStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  String _keyForUser(int userId) => 'ai_chat_sessions_user_$userId';

  Future<List<ChatSession>> loadSessions(int userId) async {
    try {
      final raw = await _storage.read(key: _keyForUser(userId));
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final sessions = decoded
          .whereType<Map<String, dynamic>>()
          .map(ChatSession.fromJson)
          .where((s) => s.messages.isNotEmpty)
          .toList();
      sessions.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return sessions;
    } catch (_) {
      return [];
    }
  }

  Future<void> saveSessions(int userId, List<ChatSession> sessions) async {
    try {
      final capped = sessions.take(_maxSessions).map((s) => s.toJson()).toList();
      await _storage.write(
        key: _keyForUser(userId),
        value: jsonEncode(capped),
      );
    } catch (_) {
      // Safe no-op in isolated test environments.
    }
  }
}
