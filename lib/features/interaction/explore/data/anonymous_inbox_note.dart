class AnonymousInboxNote {
  final String id;
  final String text;
  final DateTime sentAt;

  const AnonymousInboxNote({
    required this.id,
    required this.text,
    required this.sentAt,
  });

  factory AnonymousInboxNote.fromDatabase(Map<String, dynamic> row) {
    return AnonymousInboxNote(
      id: row['id']?.toString() ?? '',
      text: row['body']?.toString() ?? '',
      sentAt:
          DateTime.tryParse(row['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  factory AnonymousInboxNote.fromLocal(Map<String, dynamic> json) {
    return AnonymousInboxNote(
      id: json['id']?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      sentAt:
          DateTime.tryParse(json['sentAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toLocalJson() => {
    'id': id,
    'text': text,
    'sentAt': sentAt.toIso8601String(),
  };
}
