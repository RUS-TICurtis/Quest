import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> sendGameBroadcast(
  RealtimeChannel? channel, {
  required String event,
  required Map<String, dynamic> payload,
}) async {
  if (channel == null) {
    throw StateError('Game connection is not ready.');
  }
  final response = await channel.sendBroadcastMessage(
    event: event,
    payload: payload,
  );
  if (response != ChannelResponse.ok) {
    throw StateError('Game update was not sent.');
  }
}
