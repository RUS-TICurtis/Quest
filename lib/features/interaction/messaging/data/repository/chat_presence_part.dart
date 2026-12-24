part of '../chat_repository.dart';

mixin _ChatPresencePart on _ChatRepoBase {
  @override
  void recordPresenceActivity() {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null || userId != _presenceUserId) return;
    _presenceIdleTimer?.cancel();
    unawaited(_setPresenceStatus('online'));
    _presenceIdleTimer = Timer(
      const Duration(minutes: 5),
      () => unawaited(_setPresenceStatus('away')),
    );
  }

  @override
  Future<void> _ensureGlobalPresence(String userId) async {
    if (_presenceUserId == userId && _userPresenceChannel != null) return;
    _presenceIdleTimer?.cancel();
    _presenceUserId = userId;
    _localPresenceStatus = null;
    _presenceSubscribed = false;
    _globalPresenceSynced = false;
    _presenceStatusByUser.clear();
    _presenceUpdatedAtByUser.clear();
    _appLifecycleListener ??= AppLifecycleListener(
      onStateChange: (state) {
        if (state == AppLifecycleState.resumed) {
          recordPresenceActivity();
        } else {
          _presenceIdleTimer?.cancel();
          unawaited(_setPresenceStatus('away'));
        }
      },
    );
    final previous = _userPresenceChannel;
    if (previous != null) {
      unawaited(_supabase.removeChannel(previous));
    }

    final channel = _supabase.channel('user_presence_for_$userId');
    _userPresenceChannel = channel;
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'user_presence',
          callback: (payload) {
            if (payload.eventType == PostgresChangeEvent.delete) {
              final id = payload.oldRecord['user_id']?.toString();
              if (id != null) {
                _presenceStatusByUser.remove(id);
                _presenceUpdatedAtByUser.remove(id);
              }
            } else {
              _applyPresenceRecord(payload.newRecord);
            }
            _notifyLocalChange(userId);
        })
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            _presenceSubscribed = true;
            recordPresenceActivity();
            unawaited(_loadFriendPresence(userId));
            _presenceHeartbeatTimer?.cancel();
            _presenceHeartbeatTimer = Timer.periodic(
              const Duration(seconds: 30),
              (_) {
                if (_localPresenceStatus == 'online') {
                  unawaited(_setPresenceStatus('online', force: true));
                }
              },
            );
            _presenceExpiryTimer?.cancel();
            _presenceExpiryTimer = Timer.periodic(
              const Duration(seconds: 30),
              (_) => _expireStalePresence(userId),
            );
          }
        });
  }

  Future<void> _loadFriendPresence(String userId) async {
    try {
      final rows = await _supabase
          .from('user_presence')
          .select('user_id, status, updated_at');
      _presenceStatusByUser.clear();
      _presenceUpdatedAtByUser.clear();
      for (final row in rows) {
        _applyPresenceRecord(row);
      }
      _globalPresenceSynced = true;
      _notifyLocalChange(userId);
    } catch (error) {
      debugPrint('[ChatRepository] Presence load failed: $error');
    }
  }

  void _applyPresenceRecord(Map<String, dynamic> row) {
    final id = row['user_id']?.toString();
    final status = row['status']?.toString();
    final updatedAt = DateTime.tryParse(row['updated_at']?.toString() ?? '');
    if (id == null ||
        id.isEmpty ||
        status == null ||
        (status != 'online' && status != 'away') ||
        updatedAt == null) {
      return;
    }
    final age = DateTime.now().toUtc().difference(updatedAt.toUtc());
    final maxAge = status == 'online'
        ? const Duration(seconds: 90)
        : const Duration(minutes: 30);
    if (age > maxAge) {
      _presenceStatusByUser.remove(id);
      _presenceUpdatedAtByUser.remove(id);
      return;
    }
    _presenceStatusByUser[id] = status;
    _presenceUpdatedAtByUser[id] = updatedAt;
  }

  void _expireStalePresence(String userId) {
    final now = DateTime.now().toUtc();
    final expiredIds = <String>[];
    for (final entry in _presenceStatusByUser.entries) {
      final updatedAt = _presenceUpdatedAtByUser[entry.key];
      if (updatedAt == null) continue;
      final maxAge = entry.value == 'online'
          ? const Duration(seconds: 90)
          : const Duration(minutes: 30);
      if (now.difference(updatedAt.toUtc()) > maxAge) expiredIds.add(entry.key);
    }
    if (expiredIds.isEmpty) return;
    for (final id in expiredIds) {
      _presenceStatusByUser.remove(id);
      _presenceUpdatedAtByUser.remove(id);
    }
    _notifyLocalChange(userId);
  }

  Future<void> _setPresenceStatus(String status, {bool force = false}) async {
    final channel = _userPresenceChannel;
    if (!_presenceSubscribed || channel == null) return;
    if (!force && _localPresenceStatus == status) return;
    try {
      await _supabase.rpc(
        'set_user_presence',
        params: {'p_status': status},
      );
      _localPresenceStatus = status;
    } catch (error) {
      debugPrint('[ChatRepository] Presence update failed: $error');
    }
  }
}
