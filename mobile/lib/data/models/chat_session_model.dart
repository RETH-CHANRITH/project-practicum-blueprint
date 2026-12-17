import 'chat_message_model.dart';

/// Persisted conversation thread for the JobMatch AI Career Agent.
class ChatSession {
  final String id;
  final String title;
  final DateTime updatedAt;
  final List<ChatMessage> messages;

  const ChatSession({
    required this.id,
    required this.title,
    required this.updatedAt,
    required this.messages,
  });

  int get userMessageCount => messages.where((m) => m.isUser).length;

  String get lastPreview {
    for (var i = messages.length - 1; i >= 0; i--) {
      final t = messages[i].text.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (t.isNotEmpty) return t;
    }
    return '';
  }

  ChatSession copyWith({
    String? title,
    DateTime? updatedAt,
    List<ChatMessage>? messages,
  }) {
    return ChatSession(
      id: id,
      title: title ?? this.title,
      updatedAt: updatedAt ?? this.updatedAt,
      messages: messages ?? this.messages,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'updated_at': updatedAt.toIso8601String(),
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  factory ChatSession.fromJson(Map<String, dynamic> json) {
    final rawMsgs = json['messages'];
    final parsedMsgs = <ChatMessage>[];
    if (rawMsgs is List) {
      for (final item in rawMsgs) {
        if (item is Map<String, dynamic>) {
          parsedMsgs.add(ChatMessage.fromJson(item));
        }
      }
    }
    return ChatSession(
      id: (json['id'] as String?) ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      title: (json['title'] as String?) ?? 'Career Chat',
      updatedAt: DateTime.tryParse((json['updated_at'] as String?) ?? '') ??
          DateTime.now(),
      messages: parsedMsgs,
    );
  }
}
