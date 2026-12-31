class AnonymousInboxNote {
  final String id;
  final String text;
  final DateTime sentAt;
  final bool isRead;
  final String? replyText;

  const AnonymousInboxNote({
    required this.id,
    required this.text,
    required this.sentAt,
    this.isRead = false,
    this.replyText,
  });

  AnonymousInboxNote copyWith({
    bool? isRead,
    String? replyText,
  }) {
    return AnonymousInboxNote(
      id: id,
      text: text,
      sentAt: sentAt,
      isRead: isRead ?? this.isRead,
      replyText: replyText ?? this.replyText,
    );
  }

  factory AnonymousInboxNote.fromDatabase(Map<String, dynamic> row) {
    final readAt = row['read_at'];
    final isRead = (row['is_read'] as bool?) ?? (readAt != null);
    final rawReply = row['reply_text']?.toString().trim();
    return AnonymousInboxNote(
      id: row['id']?.toString() ?? '',
      text: row['body']?.toString() ?? '',
      sentAt:
          DateTime.tryParse(row['created_at']?.toString() ?? '') ??
          DateTime.now(),
      isRead: isRead,
      replyText: (rawReply != null && rawReply.isNotEmpty) ? rawReply : null,
    );
  }

  factory AnonymousInboxNote.fromLocal(Map<String, dynamic> json) {
    final rawReply = json['replyText']?.toString().trim();
    return AnonymousInboxNote(
      id: json['id']?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      sentAt:
          DateTime.tryParse(json['sentAt']?.toString() ?? '') ?? DateTime.now(),
      isRead: (json['isRead'] as bool?) ?? false,
      replyText: (rawReply != null && rawReply.isNotEmpty) ? rawReply : null,
    );
  }

  Map<String, dynamic> toLocalJson() => {
    'id': id,
    'text': text,
    'sentAt': sentAt.toIso8601String(),
    'isRead': isRead,
    if (replyText != null) 'replyText': replyText,
  };
}
