import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final localStorageServiceProvider = Provider<LocalStorageService>((ref) {
  throw UnimplementedError(
    'localStorageServiceProvider must be overridden in ProviderScope',
  );
});

/// SharedPreferences-backed storage for scalar user data and UI settings.
///
/// Caching layer assignment: this service handles small scalar values only.
/// Structured data (chat, feed, profiles, stories) lives in Hive / Isar.
class LocalStorageService {
  final SharedPreferences _prefs;

  LocalStorageService(this._prefs);

  // ── Profile keys ─────────────────────────────────────────────────────────
  static const String keyProfileUserId = 'profile_user_id';
  static const String keyProfileName = 'profile_name';
  static const String keyProfileAvatarUrl = 'profile_avatar_url';
  static const String keyProfileXp = 'profile_xp';
  static const String keyProfileLevel = 'profile_level';
  static const String keyProfileUsername = 'profile_username';
  static const String keyProfileBio = 'profile_bio';
  static const String keyProfileOnboardingCompleted = 'profile_onboarding_completed';
  static const String keyPendingAvatarPath = 'pending_avatar_path';

  // ── Notification keys ────────────────────────────────────────────────────
  static const String keyNotifyDMs = 'notify_dms';
  static const String keyNotifyGroups = 'notify_groups';
  static const String keyNotifyEvents = 'notify_events';
  static const String keyNotifyQuests = 'notify_quests';
  static const String keySoundEnabled = 'sound_enabled';
  static const String keyHapticEnabled = 'haptic_enabled';

  // ── Privacy keys ─────────────────────────────────────────────────────────
  static const String keyStoryPrivacy = 'story_privacy';
  static const String keyReadReceipts = 'read_receipts';

  // ── Data & Storage keys ──────────────────────────────────────────────────
  static const String keyWifiOnly = 'wifi_only_download';

  // ── Appearance keys ──────────────────────────────────────────────────────
  static const String keySelectedTheme = 'selected_theme';
  static const String keySelectedAccent = 'selected_accent';

  // ── Chat Interaction keys ────────────────────────────────────────────────
  static const String keyPinnedThreadIds = 'pinned_chat_thread_ids';
  static const String keyMutedThreadIds = 'muted_chat_thread_ids';
  static const String keyMarkedUnreadThreadIds = 'marked_unread_chat_thread_ids';
  static const String keyArchivedThreadIds = 'archived_chat_thread_ids';
  static const String keyCortexCoachingStyle = 'cortex_coaching_style';
  static const String keyDefaultReactionEmoji = 'default_reaction_emoji';
  static const String keyRecentReactionEmojis = 'recent_reaction_emojis';

  String getDefaultReactionEmoji() {
    return _prefs.getString(keyDefaultReactionEmoji) ?? '❤️';
  }

  Future<void> setDefaultReactionEmoji(String emoji) async {
    await _prefs.setString(keyDefaultReactionEmoji, emoji);
  }

  List<String> getRecentReactionEmojis() {
    return _prefs.getStringList(keyRecentReactionEmojis) ?? const [];
  }

  Future<void> addRecentReactionEmoji(String emoji) async {
    final trimmed = emoji.trim();
    if (trimmed.isEmpty) return;
    final list = List<String>.from(getRecentReactionEmojis())
      ..remove(trimmed)
      ..insert(0, trimmed);
    if (list.length > 12) {
      list.removeRange(12, list.length);
    }
    await _prefs.setStringList(keyRecentReactionEmojis, list);
  }

  Future<void> clearRecentReactionEmojis() async {
    await _prefs.remove(keyRecentReactionEmojis);
  }

  Set<String> getArchivedThreadIds() {
    final list = _prefs.getStringList(keyArchivedThreadIds) ?? [];
    return list.toSet();
  }

  Future<void> setThreadArchived(String threadId, bool isArchived) async {
    final set = getArchivedThreadIds();
    if (isArchived) {
      set.add(threadId);
    } else {
      set.remove(threadId);
    }
    await _prefs.setStringList(keyArchivedThreadIds, set.toList());
  }

  String getCortexCoachingStyle() {
    return _prefs.getString(keyCortexCoachingStyle) ?? 'direct';
  }

  Future<void> setCortexCoachingStyle(String style) async {
    await _prefs.setString(keyCortexCoachingStyle, style);
  }

  Set<String> getPinnedThreadIds() {
    final list = _prefs.getStringList(keyPinnedThreadIds) ?? [];
    return list.toSet();
  }

  Future<void> setThreadPinned(String threadId, bool isPinned) async {
    final set = getPinnedThreadIds();
    if (isPinned) {
      set.add(threadId);
    } else {
      set.remove(threadId);
    }
    await _prefs.setStringList(keyPinnedThreadIds, set.toList());
  }

  Set<String> getMutedThreadIds() {
    final list = _prefs.getStringList(keyMutedThreadIds) ?? [];
    return list.toSet();
  }

  Future<void> setThreadMuted(String threadId, bool isMuted) async {
    final set = getMutedThreadIds();
    if (isMuted) {
      set.add(threadId);
    } else {
      set.remove(threadId);
    }
    await _prefs.setStringList(keyMutedThreadIds, set.toList());
  }

  Set<String> getMarkedUnreadThreadIds() {
    final list = _prefs.getStringList(keyMarkedUnreadThreadIds) ?? [];
    return list.toSet();
  }

  Future<void> setThreadUnread(String threadId, bool isUnread) async {
    final set = getMarkedUnreadThreadIds();
    if (isUnread) {
      set.add(threadId);
    } else {
      set.remove(threadId);
    }
    await _prefs.setStringList(keyMarkedUnreadThreadIds, set.toList());
  }

  // ── Feed Interaction keys ────────────────────────────────────────────────
  static const String keyLikedVideoIds = 'liked_feed_video_ids';

  // ── Push Registration & Dedup keys ───────────────────────────────────────
  static const String keyPushLastRegisteredAtMs = 'push_last_registered_at_ms';
  static const String keyPushLastToken = 'push_last_token';
  static const String keyPushLastTokenType = 'push_last_token_type';
  static const String keyPushLastUserId = 'push_last_user_id';
  static const String keySeenAnnouncementIds = 'push_seen_announcement_ids';
  static const Duration announcementDedupTtl = Duration(days: 7);
  static const int _maxSeenAnnouncements = 200;

  Set<String> getLikedVideoIds() {
    final list = _prefs.getStringList(keyLikedVideoIds) ?? [];
    return list.toSet();
  }

  Future<void> setLikedVideoIds(Set<String> ids) async {
    await _prefs.setStringList(keyLikedVideoIds, ids.toList());
  }

  Future<void> setVideoLiked(String videoId, bool isLiked) async {
    final set = getLikedVideoIds();
    if (isLiked) {
      set.add(videoId);
    } else {
      set.remove(videoId);
    }
    await _prefs.setStringList(keyLikedVideoIds, set.toList());
  }

  // ── Profile methods ───────────────────────────────────────────────────────

  Future<void> saveProfile({
    String? userId,
    required String name,
    required String avatarUrl,
    required int xp,
    required int level,
    String? username,
    String? bio,
    bool onboardingCompleted = true,
  }) async {
    if (userId != null) await _prefs.setString(keyProfileUserId, userId);
    await _prefs.setString(keyProfileName, name);
    await _prefs.setString(keyProfileAvatarUrl, avatarUrl);
    await _prefs.setInt(keyProfileXp, xp);
    await _prefs.setInt(keyProfileLevel, level);
    if (username != null) await _prefs.setString(keyProfileUsername, username);
    if (bio != null) await _prefs.setString(keyProfileBio, bio);
    await _prefs.setBool(keyProfileOnboardingCompleted, onboardingCompleted);
  }

  Map<String, dynamic>? getProfile() {
    final name = _prefs.getString(keyProfileName);
    if (name == null) return null;

    return {
      'userId': _prefs.getString(keyProfileUserId),
      'name': name,
      'avatarUrl': _prefs.getString(keyProfileAvatarUrl) ?? '',
      'xp': _prefs.getInt(keyProfileXp) ?? 0,
      'level': _prefs.getInt(keyProfileLevel) ?? 1,
      'username': _prefs.getString(keyProfileUsername),
      'bio': _prefs.getString(keyProfileBio),
      'onboardingCompleted':
          _prefs.getBool(keyProfileOnboardingCompleted) ?? true,
    };
  }

  Future<void> setPendingAvatarPath(String? path) async {
    if (path == null || path.isEmpty) {
      await _prefs.remove(keyPendingAvatarPath);
    } else {
      await _prefs.setString(keyPendingAvatarPath, path);
    }
  }

  String? getPendingAvatarPath() => _prefs.getString(keyPendingAvatarPath);

  Future<void> clearProfile() async {
    for (final k in [
      keyProfileUserId,
      keyProfileName,
      keyProfileAvatarUrl,
      keyProfileXp,
      keyProfileLevel,
      keyProfileUsername,
      keyProfileBio,
      keyProfileOnboardingCompleted,
      keyPendingAvatarPath,
      keyLikedVideoIds,
      keyPushLastRegisteredAtMs,
      keyPushLastToken,
      keyPushLastTokenType,
      keyPushLastUserId,
    ]) {
      await _prefs.remove(k);
    }
  }

  // ── Push registration throttle & announcement dedup ──────────────────────

  ({int? registeredAtMs, String? token, String? tokenType, String? userId})
      getPushRegistrationState() {
    return (
      registeredAtMs: _prefs.getInt(keyPushLastRegisteredAtMs),
      token: _prefs.getString(keyPushLastToken),
      tokenType: _prefs.getString(keyPushLastTokenType),
      userId: _prefs.getString(keyPushLastUserId),
    );
  }

  Future<void> savePushRegistrationState({
    required String userId,
    required String tokenType,
    required String token,
    DateTime? now,
  }) async {
    final ts = (now ?? DateTime.now()).millisecondsSinceEpoch;
    await _prefs.setInt(keyPushLastRegisteredAtMs, ts);
    await _prefs.setString(keyPushLastToken, token);
    await _prefs.setString(keyPushLastTokenType, tokenType);
    await _prefs.setString(keyPushLastUserId, userId);
  }

  Future<void> clearPushRegistrationState() async {
    await _prefs.remove(keyPushLastRegisteredAtMs);
    await _prefs.remove(keyPushLastToken);
    await _prefs.remove(keyPushLastTokenType);
    await _prefs.remove(keyPushLastUserId);
  }

  Map<String, int> _readSeenAnnouncementsMap() {
    final raw = _prefs.getString(keySeenAnnouncementIds);
    if (raw == null || raw.isEmpty) return <String, int>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, int>{};
      final result = <String, int>{};
      for (final entry in decoded.entries) {
        final ts = entry.value;
        if (ts is int) {
          result[entry.key.toString()] = ts;
        } else if (ts is num) {
          result[entry.key.toString()] = ts.toInt();
        }
      }
      return result;
    } catch (_) {
      return <String, int>{};
    }
  }

  bool hasSeenAnnouncement(String announcementId, {DateTime? now}) {
    if (announcementId.isEmpty) return false;
    final seenMap = _readSeenAnnouncementsMap();
    final seenAtMs = seenMap[announcementId];
    if (seenAtMs == null) return false;
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    return (nowMs - seenAtMs) < announcementDedupTtl.inMilliseconds;
  }

  Future<void> markAnnouncementSeen(
    String announcementId, {
    DateTime? now,
  }) async {
    if (announcementId.isEmpty) return;
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final cutoffMs = nowMs - announcementDedupTtl.inMilliseconds;
    final seenMap = _readSeenAnnouncementsMap()
      ..removeWhere((_, ts) => ts <= cutoffMs);
    seenMap[announcementId] = nowMs;

    if (seenMap.length > _maxSeenAnnouncements) {
      final sorted = seenMap.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      seenMap
        ..clear()
        ..addEntries(sorted.take(_maxSeenAnnouncements));
    }
    await _prefs.setString(keySeenAnnouncementIds, jsonEncode(seenMap));
  }

  Future<int> pruneSeenAnnouncements({DateTime? now}) async {
    final seenMap = _readSeenAnnouncementsMap();
    if (seenMap.isEmpty) return 0;
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final cutoffMs = nowMs - announcementDedupTtl.inMilliseconds;
    final before = seenMap.length;
    seenMap.removeWhere((_, ts) => ts <= cutoffMs);
    final removed = before - seenMap.length;
    if (removed > 0) {
      if (seenMap.isEmpty) {
        await _prefs.remove(keySeenAnnouncementIds);
      } else {
        await _prefs.setString(keySeenAnnouncementIds, jsonEncode(seenMap));
      }
    }
    return removed;
  }

  // ── Typed generic accessors ───────────────────────────────────────────────

  Future<void> remove(String key) async => _prefs.remove(key);

  bool getBool(String key, {bool defaultValue = true}) =>
      _prefs.getBool(key) ?? defaultValue;

  Future<void> setBool(String key, bool value) async =>
      _prefs.setBool(key, value);

  int getInt(String key, {int defaultValue = 0}) =>
      _prefs.getInt(key) ?? defaultValue;

  Future<void> setInt(String key, int value) async =>
      _prefs.setInt(key, value);

  String? getString(String key) => _prefs.getString(key);

  Future<void> setString(String key, String value) async =>
      _prefs.setString(key, value);

  // ── Convenience settings accessors ────────────────────────────────────────

  // Notifications
  bool get notifyDMs => getBool(keyNotifyDMs, defaultValue: true);
  bool get notifyGroups => getBool(keyNotifyGroups, defaultValue: true);
  bool get notifyEvents => getBool(keyNotifyEvents, defaultValue: true);
  bool get notifyQuests => getBool(keyNotifyQuests, defaultValue: true);
  bool get soundEnabled => getBool(keySoundEnabled, defaultValue: true);
  bool get hapticEnabled => getBool(keyHapticEnabled, defaultValue: true);

  // Privacy
  String get storyPrivacy =>
      _prefs.getString(keyStoryPrivacy) ?? 'Everyone';
  bool get readReceipts => getBool(keyReadReceipts, defaultValue: true);

  // Data
  bool get wifiOnly => getBool(keyWifiOnly, defaultValue: true);

  // Appearance
  String get selectedTheme =>
      _prefs.getString(keySelectedTheme) ?? 'Midnight OLED';
  String get selectedAccent =>
      _prefs.getString(keySelectedAccent) ?? 'Quest Blue';
}
