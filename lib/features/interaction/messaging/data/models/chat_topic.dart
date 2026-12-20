/// Data model representing a row in `public.chat_topics` for forum groups.
class ChatTopic {
  final String id;
  final String roomId;
  final String? creatorId;
  final String title;
  final int iconColor;
  final String? iconEmoji;
  final bool isClosed;
  final bool isPinned;
  final bool isGeneral;
  final DateTime createdAt;

  const ChatTopic({
    required this.id,
    required this.roomId,
    this.creatorId,
    required this.title,
    this.iconColor = 0xFF3390EC,
    this.iconEmoji,
    this.isClosed = false,
    this.isPinned = false,
    this.isGeneral = false,
    required this.createdAt,
  });

  factory ChatTopic.fromJson(Map<String, dynamic> json) {
    return ChatTopic(
      id: json['id'] as String,
      roomId: json['room_id'] as String,
      creatorId: json['creator_id'] as String?,
      title: json['title'] as String? ?? 'Topic',
      iconColor: (json['icon_color'] as num?)?.toInt() ?? 0xFF3390EC,
      iconEmoji: json['icon_emoji'] as String?,
      isClosed: json['is_closed'] as bool? ?? false,
      isPinned: json['is_pinned'] as bool? ?? false,
      isGeneral: json['is_general'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
