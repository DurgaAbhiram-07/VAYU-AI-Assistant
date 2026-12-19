import 'chat_message.dart';

class ChatSession {
  final String id;
  final String title;
  final String category;
  final DateTime updatedAt;
  final List<ChatMessage> messages;

  ChatSession({
    required this.id,
    required this.title,
    this.category = 'Assistant',
    required this.updatedAt,
    required this.messages,
  });

  String get preview {
    if (messages.isEmpty) return 'Tap to start chatting';
    final last = messages.last.text.replaceAll('\n', ' ').trim();
    return last.length > 72 ? '${last.substring(0, 72)}...' : last;
  }

  ChatSession copyWith({
    String? title,
    String? category,
    DateTime? updatedAt,
    List<ChatMessage>? messages,
  }) {
    return ChatSession(
      id: id,
      title: title ?? this.title,
      category: category ?? this.category,
      updatedAt: updatedAt ?? this.updatedAt,
      messages: messages ?? this.messages,
    );
  }
}
