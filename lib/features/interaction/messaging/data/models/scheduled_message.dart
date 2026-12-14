/// Represents a message scheduled for future delivery in a chat room.
class ScheduledMessage {
  final String id;
  final String roomId;
  final String text;
  final DateTime scheduledAt;
  final String status;

  const ScheduledMessage({
    required this.id,
    required this.roomId,
    required this.text,
    required this.scheduledAt,
    this.status = 'pending',
  });

  factory ScheduledMessage.fromJson(Map<String, dynamic> json) {
    return ScheduledMessage(
      id: json['id']?.toString() ?? '',
      roomId: json['room_id']?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      scheduledAt:
          DateTime.tryParse(json['scheduled_at']?.toString() ?? '')?.toLocal() ??
              DateTime.now(),
      status: json['status']?.toString() ?? 'pending',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'room_id': roomId,
      'text': text,
      'scheduled_at': scheduledAt.toUtc().toIso8601String(),
      'status': status,
    };
  }
}
