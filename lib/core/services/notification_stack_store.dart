import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// One nested line inside a per-room (thread) system notification.
class StackedNotificationLine {
  final String sender;
  final String text;
  final DateTime at;

  const StackedNotificationLine({
    required this.sender,
    required this.text,
    required this.at,
  });
}

/// A quick inline reply captured from a notification action.
class NotificationReply {
  final String roomId;
  final String text;

  const NotificationReply({required this.roomId, required this.text});
}

/// In-memory history that lets every new message for the same chat room
/// nest into ONE bubble (Android `MessagingStyle`) instead of replacing it or
/// flooding the tray with independent alerts.
class NotificationStackStore {
  NotificationStackStore._();

  static final NotificationStackStore instance = NotificationStackStore._();

  static const int maxLinesPerRoom = 8;

  final Map<String, List<StackedNotificationLine>> _byRoom = {};

  bool get isEmpty => _byRoom.isEmpty;

  void add(String roomId, {required String sender, required String text}) {
    final lines = _byRoom.putIfAbsent(roomId, () => []);
    lines.add(
      StackedNotificationLine(sender: sender, text: text, at: DateTime.now()),
    );
    if (lines.length > maxLinesPerRoom) {
      lines.removeRange(0, lines.length - maxLinesPerRoom);
    }
  }

  void clear(String roomId) => _byRoom.remove(roomId);

  void clearAll() => _byRoom.clear();

  MessagingStyleInformation? buildStyle(
    String roomId, {
    required String title,
    required bool isGroup,
  }) {
    final lines = _byRoom[roomId];
    if (lines == null || lines.isEmpty) return null;
    return MessagingStyleInformation(
      const Person(name: 'You', key: 'me'),
      conversationTitle: title,
      groupConversation: isGroup,
      messages: [
        for (final l in lines)
          Message(
            l.text,
            l.at,
            Person(name: l.sender, key: l.sender),
          ),
      ],
    );
  }
}
