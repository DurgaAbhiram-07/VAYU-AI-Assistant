import 'dart:typed_data';

enum MessageRole { user, assistant }

class ChatMessage {
  final String id;
  final MessageRole role;
  final String text;
  final Uint8List? imageBytes;
  final List<String> actionChips;
  final DateTime timestamp;
  final String? traceId;
  final String? feedback; // 'up' | 'down' | null

  ChatMessage({
    required this.id,
    required this.role,
    required this.text,
    this.imageBytes,
    this.actionChips = const [],
    DateTime? timestamp,
    this.traceId,
    this.feedback,
  }) : timestamp = timestamp ?? DateTime.now();

  ChatMessage copyWith({
    String? text,
    List<String>? actionChips,
    String? traceId,
    String? feedback,
  }) {
    return ChatMessage(
      id: id,
      role: role,
      text: text ?? this.text,
      imageBytes: imageBytes,
      actionChips: actionChips ?? this.actionChips,
      timestamp: timestamp,
      traceId: traceId ?? this.traceId,
      feedback: feedback ?? this.feedback,
    );
  }
}
