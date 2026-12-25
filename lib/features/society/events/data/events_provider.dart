import 'package:quest/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'events_repository.dart';

class Event {
  final String id;
  final String communityId;
  final String title;
  final String host;
  final String date;
  final String time;
  final String location;
  final int attendeesCount;
  final String imageUrl;
  final String category;
  final Color accentColor;
  final String description;
  final int xpReward;
  final bool isRsvpd;
  final String? muxPlaybackId;
  final String? videoUrl;
  final double? latitude;
  final double? longitude;
  final DateTime? startsAt;

  Event({
    required this.id,
    required this.communityId,
    required this.title,
    this.host = 'Quest Guild',
    required this.date,
    required this.time,
    required this.location,
    this.attendeesCount = 0,
    this.imageUrl =
        'https://images.unsplash.com/photo-1540575467063-178a50c2df87?w=800',
    required this.category,
    this.accentColor = AppColors.questBlue,
    required this.description,
    this.xpReward = 150,
    this.isRsvpd = false,
    this.muxPlaybackId,
    this.videoUrl,
    this.latitude,
    this.longitude,
    this.startsAt,
  });

  bool get hasCoordinates => latitude != null && longitude != null;

  Event copyWith({
    String? id,
    String? communityId,
    String? title,
    String? host,
    String? date,
    String? time,
    String? location,
    int? attendeesCount,
    String? imageUrl,
    String? category,
    Color? accentColor,
    String? description,
    int? xpReward,
    bool? isRsvpd,
    String? muxPlaybackId,
    String? videoUrl,
    double? latitude,
    double? longitude,
    DateTime? startsAt,
  }) {
    return Event(
      id: id ?? this.id,
      communityId: communityId ?? this.communityId,
      title: title ?? this.title,
      host: host ?? this.host,
      date: date ?? this.date,
      time: time ?? this.time,
      location: location ?? this.location,
      attendeesCount: attendeesCount ?? this.attendeesCount,
      imageUrl: imageUrl ?? this.imageUrl,
      category: category ?? this.category,
      accentColor: accentColor ?? this.accentColor,
      description: description ?? this.description,
      xpReward: xpReward ?? this.xpReward,
      isRsvpd: isRsvpd ?? this.isRsvpd,
      muxPlaybackId: muxPlaybackId ?? this.muxPlaybackId,
      videoUrl: videoUrl ?? this.videoUrl,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      startsAt: startsAt ?? this.startsAt,
    );
  }

  factory Event.fromJson(Map<String, dynamic> json) {
    return Event(
      id: json['id']?.toString() ?? '',
      communityId:
          (json['communityId'] ?? json['community_id'])?.toString() ?? '',
      title: json['title'] as String? ?? 'Event',
      host: json['host'] as String? ?? 'Quest Guild',
      date: json['date'] as String? ?? 'Upcoming',
      time: json['time'] as String? ?? 'TBD',
      location: json['location'] as String? ?? 'Virtual',
      attendeesCount:
          (json['attendeesCount'] ?? json['attendees_count'] as num?)?.toInt() ??
              0,
      imageUrl: (json['imageUrl'] ?? json['image_url']) as String? ??
          'https://images.unsplash.com/photo-1540575467063-178a50c2df87?w=800',
      category: json['category'] as String? ?? 'General',
      accentColor: Color(
        (json['accentColor'] ?? json['accent_color'] as num?)?.toInt() ??
            AppColors.questBlue.toARGB32(),
      ),
      description: json['description'] as String? ?? '',
      xpReward: (json['xpReward'] ?? json['xp_reward'] as num?)?.toInt() ?? 150,
      isRsvpd: (json['isRsvpd'] ?? json['is_rsvpd']) as bool? ?? false,
      muxPlaybackId:
          (json['muxPlaybackId'] ?? json['mux_playback_id']) as String?,
      videoUrl: (json['videoUrl'] ?? json['video_url']) as String?,
      latitude: (json['latitude'] ?? json['lat'] as num?)?.toDouble(),
      longitude: (json['longitude'] ?? json['lng'] as num?)?.toDouble(),
      startsAt: json['starts_at'] != null
          ? DateTime.tryParse(json['starts_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'communityId': communityId,
      'title': title,
      'host': host,
      'date': date,
      'time': time,
      'location': location,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (startsAt != null) 'starts_at': startsAt!.toUtc().toIso8601String(),
      'attendeesCount': attendeesCount,
      'imageUrl': imageUrl,
      'category': category,
      'accentColor': accentColor.toARGB32(),
      'description': description,
      'xpReward': xpReward,
      'isRsvpd': isRsvpd,
      'muxPlaybackId': muxPlaybackId,
      'videoUrl': videoUrl,
    };
  }
}

class EventsState {
  final List<Event> events;
  final String selectedFilter;

  EventsState({required this.events, this.selectedFilter = 'All'});

  factory EventsState.initial() {
    return EventsState(events: []);
  }

  List<Event> get filteredEvents {
    if (selectedFilter == 'All') return events;
    return events
        .where((e) => e.category.toLowerCase() == selectedFilter.toLowerCase())
        .toList();
  }

  EventsState copyWith({List<Event>? events, String? selectedFilter}) {
    return EventsState(
      events: events ?? this.events,
      selectedFilter: selectedFilter ?? this.selectedFilter,
    );
  }
}

class EventsNotifier extends AsyncNotifier<EventsState> {
  late EventsRepository _repository;

  @override
  Future<EventsState> build() async {
    _repository = ref.watch(eventsRepositoryProvider);
    final events = await _repository.getEvents();

    // Only watch rsvpdEventIds to avoid rebuilding on unrelated user state changes
    // (name, level, streak, etc.) — .select() narrows the dependency.
    final rsvpdIds = ref.watch(
      userProvider.select((async) => async.value?.rsvpdEventIds ?? <String>[]),
    );

    // Update the isRsvpd field on events based on user state
    final updatedEvents = events
        .map((e) => e.copyWith(isRsvpd: rsvpdIds.contains(e.id)))
        .toList();

    return EventsState(events: updatedEvents);
  }

  void setFilter(String filter) {
    final currentState = state.value;
    if (currentState == null) return;
    state = AsyncData(currentState.copyWith(selectedFilter: filter));
  }

  Future<void> toggleRsvp(String eventId) async {
    // We now just delegate to the userProvider.
    // Since we watch userProvider in build(), this provider will automatically rebuild
    // with the updated RSVP statuses when the user state changes.
    // The database maintains the attendee count from event_rsvps. The client
    // must never write shared event counters directly.

    final currentState = state.value;
    if (currentState == null) return;

    final eventIndex = currentState.events.indexWhere((e) => e.id == eventId);
    if (eventIndex == -1) return;

    final event = currentState.events[eventIndex];
    final isCurrentlyRsvpd = event.isRsvpd;

    final updatedEvent = event.copyWith(
      attendeesCount: isCurrentlyRsvpd
          ? event.attendeesCount - 1
          : event.attendeesCount + 1,
      // isRsvpd is derived from user state, but we can optimistically update it for immediate UI feedback
      isRsvpd: !isCurrentlyRsvpd,
    );

    final updatedEvents = List<Event>.from(currentState.events);
    updatedEvents[eventIndex] = updatedEvent;

    // Optimistic UI update
    state = AsyncData(currentState.copyWith(events: updatedEvents));

    // Persist the user's RSVP. A database trigger updates the shared attendee
    // count atomically, without granting clients UPDATE access to events.

    // Toggle RSVP on the user (which adds/removes XP and saves to user repository)
    await ref.read(userProvider.notifier).toggleRsvpEvent(eventId);
  }

  Future<void> addEvent(Event newEvent) async {
    final currentState = state.value;
    if (currentState == null) return;

    try {
      final persistedEvent = await _repository.addEvent(newEvent);
      state = AsyncData(
        currentState.copyWith(events: [persistedEvent, ...currentState.events]),
      );
    } catch (_) {
      // Optimistic local state fallback if offline or table unreachable
      state = AsyncData(
        currentState.copyWith(events: [newEvent, ...currentState.events]),
      );
    }
  }

  Event? getEventById(String eventId) {
    final currentState = state.value;
    if (currentState == null) return null;

    try {
      return currentState.events.firstWhere((e) => e.id == eventId);
    } catch (_) {
      return currentState.events.isNotEmpty ? currentState.events.first : null;
    }
  }
}

final eventsProvider = AsyncNotifierProvider<EventsNotifier, EventsState>(() {
  return EventsNotifier();
});
