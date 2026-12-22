import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NotificationModel {
  final String id;
  final String userId;
  final String type;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final bool read;
  final DateTime createdAt;

  const NotificationModel({
    required this.id,
    required this.userId,
    required this.type,
    required this.title,
    required this.body,
    this.data = const {},
    this.read = false,
    required this.createdAt,
  });

  String? get actionRoute {
    final route = data['route'] ?? data['action_route'] ?? data['url'];
    if (route is String && route.isNotEmpty) return route;
    return null;
  }

  NotificationModel copyWith({
    String? id,
    String? userId,
    String? type,
    String? title,
    String? body,
    Map<String, dynamic>? data,
    bool? read,
    DateTime? createdAt,
  }) {
    return NotificationModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      type: type ?? this.type,
      title: title ?? this.title,
      body: body ?? this.body,
      data: data ?? this.data,
      read: read ?? this.read,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    return NotificationModel(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      type: json['type'] as String? ?? 'system',
      title: json['title'] as String? ?? 'Notification',
      body: json['body'] as String? ?? '',
      data: json['data'] is Map<String, dynamic>
          ? json['data'] as Map<String, dynamic>
          : const {},
      read: json['read'] as bool? ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'type': type,
      'title': title,
      'body': body,
      'data': data,
      'read': read,
      'created_at': createdAt.toIso8601String(),
    };
  }
}

class NotificationsNotifier extends AsyncNotifier<List<NotificationModel>> {
  @override
  Future<List<NotificationModel>> build() async {
    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    if (userId != null) {
      final channel = client
          .channel('notifications_for_$userId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: _handleNotificationChange,
          )
          .subscribe();
      ref.onDispose(() => unawaited(client.removeChannel(channel)));
    }
    return _fetchNotifications();
  }

  Future<List<NotificationModel>> _fetchNotifications() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return const [];

    final response = await client
        .from('notifications')
        .select()
        .eq('user_id', user.id)
        .order('created_at', ascending: false)
        .limit(50);

    return (response as List<dynamic>)
        .map((json) => NotificationModel.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  void _handleNotificationChange(PostgresChangePayload payload) {
    final id = payload.eventType == PostgresChangeEvent.delete
        ? payload.oldRecord['id']?.toString()
        : payload.newRecord['id']?.toString();
    if (id == null || id.isEmpty) return;
    final notifications = [...(state.value ?? const <NotificationModel>[])];
    if (payload.eventType == PostgresChangeEvent.delete) {
      notifications.removeWhere((item) => item.id == id);
    } else {
      final item = NotificationModel.fromJson(payload.newRecord);
      final index = notifications.indexWhere((existing) => existing.id == id);
      if (index == -1) {
        notifications.insert(0, item);
      } else {
        notifications[index] = item;
      }
    }
    notifications.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    state = AsyncValue.data(notifications.take(50).toList());
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _fetchNotifications());
  }

  Future<void> markAsRead(String notifId) async {
    final currentList = state.value ?? [];
    state = AsyncValue.data([
      for (final n in currentList)
        if (n.id == notifId) n.copyWith(read: true) else n,
    ]);

    try {
      await Supabase.instance.client
          .from('notifications')
          .update({'read': true})
          .eq('id', notifId);
    } catch (_) {}
  }

  Future<void> markAllAsRead() async {
    final user = Supabase.instance.client.auth.currentUser;
    final currentList = state.value ?? [];
    state = AsyncValue.data([
      for (final n in currentList) n.copyWith(read: true),
    ]);

    if (user != null) {
      try {
        await Supabase.instance.client
            .from('notifications')
            .update({'read': true})
            .eq('user_id', user.id);
      } catch (_) {}
    }
  }

  Future<void> deleteNotification(String notifId) async {
    final currentList = state.value ?? [];
    state = AsyncValue.data(
      currentList.where((n) => n.id != notifId).toList(),
    );

    try {
      await Supabase.instance.client
          .from('notifications')
          .delete()
          .eq('id', notifId);
    } catch (_) {}
  }
}

final notificationsProvider =
    AsyncNotifierProvider<NotificationsNotifier, List<NotificationModel>>(
  NotificationsNotifier.new,
);
