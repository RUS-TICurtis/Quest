import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'events_provider.dart';

abstract class EventsRepository {
  Future<List<Event>> getEvents();
  Future<Event> addEvent(Event event);
}

class SupabaseEventsRepository implements EventsRepository {
  final SupabaseClient _client;

  SupabaseEventsRepository(this._client);

  @override
  Future<List<Event>> getEvents() async {
    try {
      final data = await _client
          .from('events')
          .select()
          .order('createdAt', ascending: false)
          .limit(100);
      return (data as List<dynamic>)
          .map((json) => Event.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<Event> addEvent(Event event) async {
    final payload = event.toJson();
    // Creator identity is supplied by the authenticated session, never by form input.
    payload['created_by'] = _client.auth.currentUser?.id;
    // If id is empty or a timestamp, let Supabase generate UUID or use payload
    if (event.id.isEmpty) {
      payload.remove('id');
    }
    final data = await _client
        .from('events')
        .insert(payload)
        .select()
        .single();
    return Event.fromJson(data);
  }
}

final eventsRepositoryProvider = Provider<EventsRepository>((ref) {
  return SupabaseEventsRepository(Supabase.instance.client);
});
