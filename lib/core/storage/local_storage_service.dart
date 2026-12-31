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
  static const String keyFeedMuted = 'feed_video_muted';
  static const String keyGalleryMediaVisibility = 'gallery_media_visibility';
  static const String keyRoomMediaVisibilityMap = 'room_media_visibility_map';
  static const String keyLastLocalBackupAtMs = 'last_local_backup_at_ms';
  static const String keyStorageMigrationV1Done = 'storage_migration_v1_done';

  // ── Radar Map & Privacy keys ─────────────────────────────────────────────
  static const String keyRadarVisibilityMode = 'radar_visibility_mode';
  static const String keyRadarGhostUntilMs = 'radar_ghost_until_ms';
  static const String keyRadarFuzzyLocation = 'radar_fuzzy_location';
  static const String keyRadarStatusEmoji = 'radar_status_emoji';
  static const String keyRadarStatusText = 'radar_status_text';
  static const String keyRadarProximityKm = 'radar_proximity_km';
  static const String keyLastMaintenanceAtMs = 'last_maintenance_at_ms';

  // ── Appearance keys ──────────────────────────────────────────────────────
  static const String keySelectedTheme = 'selected_theme';
  static const String keySelectedAccent = 'selected_accent';

  // ── Chat Interaction keys ────────────────────────────────────────────────
  static const String keyPinnedThreadIds = 'pinned_chat_thread_ids';
  static const String keyMutedThreadIds = 'muted_chat_thread_ids';
  static const String keyMutedUntilMap = 'muted_chat_thread_until_ms';
  static const String keyHiddenMessageIds = 'hidden_chat_message_ids';
  static const String keyMarkedUnreadThreadIds = 'marked_unread_chat_thread_ids';
  static const String keyArchivedThreadIds = 'archived_chat_thread_ids';
  static const String keyArchiveBannerHidden = 'archive_banner_hidden';
  static const String keyCortexCoachingStyle = 'cortex_coaching_style';
  static const String keyDefaultReactionEmoji = 'default_reaction_emoji';
  static const String keyRecentReactionEmojis = 'recent_reaction_emojis';
  static const String keyHomeFeedCachedCount = 'home_feed_cached_count';
  static const String keyHomeFeedCachedIds = 'home_feed_cached_ids';

  ({int count, List<String> ids}) getHomeFeedCache() {
    final ids = _prefs.getStringList(keyHomeFeedCachedIds) ?? const <String>[];
    final count = _prefs.getInt(keyHomeFeedCachedCount) ?? ids.length;
    return (count: count.clamp(0, 10), ids: ids);
  }

  Future<void> saveHomeFeedCache({
    required int count,
    required List<String> ids,
  }) async {
    await _prefs.setInt(keyHomeFeedCachedCount, count.clamp(0, 10));
    await _prefs.setStringList(keyHomeFeedCachedIds, ids.take(10).toList());
  }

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

  bool isArchiveBannerHidden() {
    return _prefs.getBool(keyArchiveBannerHidden) ?? false;
  }

  Future<void> setArchiveBannerHidden(bool hidden) async {
    await _prefs.setBool(keyArchiveBannerHidden, hidden);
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

  Map<String, int> _readMutedUntilMap() {
    final raw = _prefs.getString(keyMutedUntilMap);
    if (raw == null || raw.isEmpty) return <String, int>{};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, (v as num).toInt()));
    } catch (_) {
      return <String, int>{};
    }
  }

  Future<void> _writeMutedUntilMap(Map<String, int> map) async {
    if (map.isEmpty) {
      await _prefs.remove(keyMutedUntilMap);
    } else {
      await _prefs.setString(keyMutedUntilMap, jsonEncode(map));
    }
  }

  int? getMutedUntilMs(String threadId) {
    final map = _readMutedUntilMap();
    final until = map[threadId];
    if (until == null) return null;
    if (until <= DateTime.now().millisecondsSinceEpoch) return null;
    return until;
  }

  Future<void> setMutedUntilMs(String threadId, int? epochMs) async {
    final map = _readMutedUntilMap();
    if (epochMs == null) {
      map.remove(threadId);
    } else {
      map[threadId] = epochMs;
    }
    await _writeMutedUntilMap(map);
  }

  Set<String> getMutedThreadIds() {
    final list = _prefs.getStringList(keyMutedThreadIds) ?? [];
    final set = list.toSet();
    final map = _readMutedUntilMap();
    if (map.isNotEmpty) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final expired = map.entries
          .where((e) => e.value <= nowMs)
          .map((e) => e.key)
          .toList();
      if (expired.isNotEmpty) {
        for (final id in expired) {
          set.remove(id);
          map.remove(id);
        }
        _prefs.setStringList(keyMutedThreadIds, set.toList());
        _writeMutedUntilMap(map);
      }
    }
    return set;
  }

  Future<void> setThreadMuted(String threadId, bool isMuted) async {
    final set = getMutedThreadIds();
    if (isMuted) {
      set.add(threadId);
    } else {
      set.remove(threadId);
      await setMutedUntilMs(threadId, null);
    }
    await _prefs.setStringList(keyMutedThreadIds, set.toList());
  }

  Set<String> getHiddenMessageIds() {
    final list = _prefs.getStringList(keyHiddenMessageIds) ?? [];
    return list.toSet();
  }

  Future<void> addHiddenMessageId(String messageId) async {
    final set = getHiddenMessageIds();
    if (set.add(messageId)) {
      await _prefs.setStringList(keyHiddenMessageIds, set.toList());
    }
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
      keyPinnedThreadIds,
      keyMutedThreadIds,
      keyMarkedUnreadThreadIds,
      keyArchivedThreadIds,
      keyRoomMediaVisibilityMap,
      keySeenAnnouncementIds,
      keyDefaultReactionEmoji,
      keyRecentReactionEmojis,
      keyCortexCoachingStyle,
      keyLastLocalBackupAtMs,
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

  // Data & Storage
  bool get wifiOnly => getBool(keyWifiOnly, defaultValue: true);

  bool get feedMuted => getBool(keyFeedMuted, defaultValue: false);

  Future<void> setFeedMuted(bool muted) async => setBool(keyFeedMuted, muted);

  /// Global Gallery visibility for received Quest Images & Videos.
  /// Defaults to `false` (Private by default — stored in `Private/` with `.nomedia`).
  bool get galleryMediaVisibility =>
      getBool(keyGalleryMediaVisibility, defaultValue: false);

  Future<void> setGalleryMediaVisibility(bool visible) async =>
      setBool(keyGalleryMediaVisibility, visible);

  /// Per-chat override map: `roomId -> 'default' | 'show' | 'hide'`.
  Map<String, String> getRoomMediaVisibilityMap() {
    final raw = _prefs.getString(keyRoomMediaVisibilityMap);
    if (raw == null || raw.isEmpty) return <String, String>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, String>{};
      return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
    } catch (_) {
      return <String, String>{};
    }
  }

  /// Returns `'default'`, `'show'`, or `'hide'` for [roomId].
  String getRoomMediaVisibility(String roomId) {
    return getRoomMediaVisibilityMap()[roomId] ?? 'default';
  }

  Future<void> setRoomMediaVisibility(String roomId, String mode) async {
    final map = getRoomMediaVisibilityMap();
    if (mode == 'default') {
      map.remove(roomId);
    } else {
      map[roomId] = mode;
    }
    await _prefs.setString(keyRoomMediaVisibilityMap, jsonEncode(map));
  }

  /// Resolves whether incoming images/videos for [roomId] should appear in Gallery.
  bool shouldShowMediaInGallery({String? roomId}) {
    if (roomId != null && roomId.isNotEmpty) {
      final override = getRoomMediaVisibility(roomId);
      if (override == 'show') return true;
      if (override == 'hide') return false;
    }
    return galleryMediaVisibility;
  }

  int? get lastLocalBackupAtMs => _prefs.getInt(keyLastLocalBackupAtMs);

  Future<void> setLastLocalBackupAtMs(int timestampMs) async =>
      _prefs.setInt(keyLastLocalBackupAtMs, timestampMs);

  bool get isStorageMigrationV1Done =>
      getBool(keyStorageMigrationV1Done, defaultValue: false);

  Future<void> setStorageMigrationV1Done() async =>
      setBool(keyStorageMigrationV1Done, true);

  /// Exports user-configurable settings & chat preferences for `Quest/Backups/settings_backup.json`.
  Map<String, dynamic> exportSettingsBackupMap() {
    return {
      'version': 1,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'selectedTheme': selectedTheme,
      'selectedAccent': selectedAccent,
      'wifiOnly': wifiOnly,
      'galleryMediaVisibility': galleryMediaVisibility,
      'roomMediaVisibilityMap': getRoomMediaVisibilityMap(),
      'pinnedThreadIds': getPinnedThreadIds().toList(),
      'mutedThreadIds': getMutedThreadIds().toList(),
      'archivedThreadIds': getArchivedThreadIds().toList(),
      'cortexCoachingStyle': getCortexCoachingStyle(),
      'defaultReactionEmoji': getDefaultReactionEmoji(),
      'recentReactionEmojis': getRecentReactionEmojis(),
      'storyPrivacy': storyPrivacy,
      'readReceipts': readReceipts,
    };
  }

  /// Restores user settings from a decoded `settings_backup.json` map.
  Future<void> importSettingsBackupMap(Map<String, dynamic> data) async {
    if (data['selectedTheme'] is String) {
      await _prefs.setString(keySelectedTheme, data['selectedTheme'] as String);
    }
    if (data['selectedAccent'] is String) {
      await _prefs.setString(keySelectedAccent, data['selectedAccent'] as String);
    }
    if (data['wifiOnly'] is bool) {
      await _prefs.setBool(keyWifiOnly, data['wifiOnly'] as bool);
    }
    if (data['galleryMediaVisibility'] is bool) {
      await _prefs.setBool(
        keyGalleryMediaVisibility,
        data['galleryMediaVisibility'] as bool,
      );
    }
    if (data['roomMediaVisibilityMap'] is Map) {
      await _prefs.setString(
        keyRoomMediaVisibilityMap,
        jsonEncode(data['roomMediaVisibilityMap']),
      );
    }
    if (data['pinnedThreadIds'] is List) {
      await _prefs.setStringList(
        keyPinnedThreadIds,
        (data['pinnedThreadIds'] as List).map((e) => e.toString()).toList(),
      );
    }
    if (data['mutedThreadIds'] is List) {
      await _prefs.setStringList(
        keyMutedThreadIds,
        (data['mutedThreadIds'] as List).map((e) => e.toString()).toList(),
      );
    }
    if (data['archivedThreadIds'] is List) {
      await _prefs.setStringList(
        keyArchivedThreadIds,
        (data['archivedThreadIds'] as List).map((e) => e.toString()).toList(),
      );
    }
    if (data['cortexCoachingStyle'] is String) {
      await _prefs.setString(
        keyCortexCoachingStyle,
        data['cortexCoachingStyle'] as String,
      );
    }
    if (data['defaultReactionEmoji'] is String) {
      await _prefs.setString(
        keyDefaultReactionEmoji,
        data['defaultReactionEmoji'] as String,
      );
    }
    if (data['recentReactionEmojis'] is List) {
      await _prefs.setStringList(
        keyRecentReactionEmojis,
        (data['recentReactionEmojis'] as List).map((e) => e.toString()).toList(),
      );
    }
    if (data['storyPrivacy'] is String) {
      await _prefs.setString(keyStoryPrivacy, data['storyPrivacy'] as String);
    }
    if (data['readReceipts'] is bool) {
      await _prefs.setBool(keyReadReceipts, data['readReceipts'] as bool);
    }
  }

  // Appearance
  String get selectedTheme =>
      _prefs.getString(keySelectedTheme) ?? 'Midnight OLED';
  String get selectedAccent =>
      _prefs.getString(keySelectedAccent) ?? 'Quest Blue';

  // Radar Privacy
  String get radarVisibilityMode =>
      _prefs.getString(keyRadarVisibilityMode) ?? 'ghost';
  Future<void> setRadarVisibilityMode(String mode) =>
      _prefs.setString(keyRadarVisibilityMode, mode);

  int? get radarGhostUntilMs => _prefs.getInt(keyRadarGhostUntilMs);
  Future<void> setRadarGhostUntilMs(int? ms) => ms == null
      ? _prefs.remove(keyRadarGhostUntilMs)
      : _prefs.setInt(keyRadarGhostUntilMs, ms);

  bool get radarFuzzyLocation => _prefs.getBool(keyRadarFuzzyLocation) ?? true;
  Future<void> setRadarFuzzyLocation(bool value) =>
      _prefs.setBool(keyRadarFuzzyLocation, value);

  String get radarStatusEmoji => _prefs.getString(keyRadarStatusEmoji) ?? '';
  Future<void> setRadarStatusEmoji(String emoji) =>
      _prefs.setString(keyRadarStatusEmoji, emoji);

  String get radarStatusText => _prefs.getString(keyRadarStatusText) ?? '';
  Future<void> setRadarStatusText(String text) =>
      _prefs.setString(keyRadarStatusText, text);

  int get radarProximityKm => _prefs.getInt(keyRadarProximityKm) ?? 15;
  Future<void> setRadarProximityKm(int km) =>
      _prefs.setInt(keyRadarProximityKm, km);

  int? get lastMaintenanceAtMs => _prefs.getInt(keyLastMaintenanceAtMs);
  Future<void> setLastMaintenanceAtMs(int ms) =>
      _prefs.setInt(keyLastMaintenanceAtMs, ms);
}
