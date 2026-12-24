import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:quest/core/storage/database/drift_mappers.dart';
import 'package:quest/core/storage/database/quest_database.dart';
import 'package:quest/core/storage/models/cached_feed_video.dart';
import 'package:quest/core/storage/models/cached_member_profile.dart';
import 'package:quest/core/storage/models/cached_story.dart';
import 'package:quest/core/storage/models/local_chat_message.dart';
import 'package:quest/core/storage/models/local_chat_room.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';

final localDatabaseProvider = Provider<LocalDatabaseService>((ref) {
  throw UnimplementedError(
    'localDatabaseProvider must be overridden in ProviderScope',
  );
});

/// Unified local database facade backed by **Drift (SQLite `queststore.db`, WAL + FTS5)**.
///
/// Maintains a lightweight write-through in-memory mirror hydrated on [init] so
/// stale-while-revalidate UI reads remain synchronous (0 ms) while all writes
/// persist durably to SQLite and emit reactive streams.
class LocalDatabaseService {
  final QuestDatabase db;
  final QuestStorageDirectories? directories;

  final Map<String, LocalChatRoom> _chatRoomsCache = {};
  final Map<String, LocalChatMessage> _chatMessagesCache = {};
  final Map<String, CachedFeedVideo> _feedVideosCache = {};
  final Map<String, CachedMemberProfile> _profilesCache = {};
  final Map<String, CachedStory> _storiesCache = {};

  final StreamController<void> _chatRoomsChanged =
      StreamController<void>.broadcast();
  final StreamController<void> _chatMessagesChanged =
      StreamController<void>.broadcast();

  LocalDatabaseService({
    QuestDatabase? database,
    this.directories,
  }) : db = database ?? QuestDatabase();

  Stream<void> get onChatRoomsChanged => _chatRoomsChanged.stream;
  Stream<void> get onChatMessagesChanged => _chatMessagesChanged.stream;

  /// Initializes Drift (`queststore.db`) and hydrates the write-through cache.
  ///
  /// Reads are started together so independent cache tables do not incur five
  /// sequential query round-trips. All caches are still fully hydrated before
  /// this method completes, preserving the synchronous stale-while-revalidate
  /// contract used by chat, feed, profile, and story repositories.
  Future<void> init() async {
    await Future.wait<void>([
      db.select(db.chatRooms).get().then((rooms) {
        _chatRoomsCache
          ..clear()
          ..addEntries(
            rooms.map(
              (r) => MapEntry(r.roomId, QuestDriftMappers.roomFromRow(r)),
            ),
          );
      }),
      db.select(db.chatMessages).get().then((messages) {
        _chatMessagesCache
          ..clear()
          ..addEntries(
            messages.map(
              (m) => MapEntry(
                m.messageId,
                QuestDriftMappers.messageFromRow(m),
              ),
            ),
          );
      }),
      db.select(db.feedVideos).get().then((videos) {
        _feedVideosCache
          ..clear()
          ..addEntries(
            videos.map(
              (v) => MapEntry(v.videoId, QuestDriftMappers.feedFromRow(v)),
            ),
          );
      }),
      db.select(db.memberProfiles).get().then((profiles) {
        _profilesCache
          ..clear()
          ..addEntries(
            profiles.map(
              (profile) => MapEntry(
                profile.userId,
                QuestDriftMappers.profileFromRow(profile),
              ),
            ),
          );
      }),
      db.select(db.stories).get().then((stories) {
        _storiesCache
          ..clear()
          ..addEntries(
            stories.map(
              (story) => MapEntry(
                story.storyId,
                QuestDriftMappers.storyFromRow(story),
              ),
            ),
          );
      }),
    ]);
  }

  // ── Chat Room helpers ─────────────────────────────────────────────────────

  Iterable<LocalChatRoom> get allChatRooms => _chatRoomsCache.values;

  bool containsChatRoom(String roomId) => _chatRoomsCache.containsKey(roomId);

  LocalChatRoom? getChatRoom(String roomId) => _chatRoomsCache[roomId];

  Future<void> putChatRoom(LocalChatRoom room) async {
    _chatRoomsCache[room.roomId] = room;
    await db
        .into(db.chatRooms)
        .insertOnConflictUpdate(QuestDriftMappers.roomToCompanion(room));
    _chatRoomsChanged.add(null);
  }

  Future<void> deleteChatRoom(String roomId) async {
    _chatRoomsCache.remove(roomId);
    await (db.delete(db.chatRooms)..where((t) => t.roomId.equals(roomId))).go();
    _chatRoomsChanged.add(null);
  }

  // ── Chat Message helpers ──────────────────────────────────────────────────

  Iterable<LocalChatMessage> get allChatMessages => _chatMessagesCache.values;

  LocalChatMessage? getChatMessage(String messageId) =>
      _chatMessagesCache[messageId];

  List<LocalChatMessage> getMessagesForRoom(String roomId) {
    return _chatMessagesCache.values
        .where((m) => m.roomId == roomId)
        .toList();
  }

  Future<void> putChatMessage(LocalChatMessage message) async {
    _chatMessagesCache[message.messageId] = message;
    await db
        .into(db.chatMessages)
        .insertOnConflictUpdate(QuestDriftMappers.messageToCompanion(message));
    _chatMessagesChanged.add(null);
  }

  /// Atomically replaces [oldMessageId] (e.g. optimistic client temp ID) with
  /// [newMessage] (e.g. server-confirmed row) inside one cache update and one
  /// Drift transaction, emitting only a single change notification.
  Future<void> replaceChatMessage({
    required String oldMessageId,
    required LocalChatMessage newMessage,
  }) async {
    if (oldMessageId != newMessage.messageId) {
      _chatMessagesCache.remove(oldMessageId);
    }
    _chatMessagesCache[newMessage.messageId] = newMessage;
    await db.transaction(() async {
      if (oldMessageId != newMessage.messageId) {
        await (db.delete(db.chatMessages)
              ..where((t) => t.messageId.equals(oldMessageId)))
            .go();
      }
      await db
          .into(db.chatMessages)
          .insertOnConflictUpdate(QuestDriftMappers.messageToCompanion(newMessage));
    });
    _chatMessagesChanged.add(null);
  }

  Future<void> deleteChatMessage(String messageId) async {
    _chatMessagesCache.remove(messageId);
    await (db.delete(db.chatMessages)
          ..where((t) => t.messageId.equals(messageId)))
        .go();
    _chatMessagesChanged.add(null);
  }

  Future<void> deleteMessagesForRoom(String roomId) async {
    _chatMessagesCache.removeWhere((_, m) => m.roomId == roomId);
    await (db.delete(db.chatMessages)..where((t) => t.roomId.equals(roomId)))
        .go();
    _chatMessagesChanged.add(null);
  }

  /// Paginated SQLite query for loading older messages in chunks.
  Future<List<LocalChatMessage>> getMessagesPage(
    String roomId, {
    int limit = 50,
    int offset = 0,
  }) async {
    final rows = await (db.select(db.chatMessages)
          ..where((m) => m.roomId.equals(roomId))
          ..orderBy([(m) => OrderingTerm.desc(m.createdAt)])
          ..limit(limit, offset: offset))
        .get();
    return rows.map(QuestDriftMappers.messageFromRow).toList();
  }

  /// Instant SQLite FTS5 full-text keyword search across local chat messages.
  Future<List<LocalChatMessage>> searchMessagesFts(
    String query, {
    String? roomId,
    int limit = 50,
  }) async {
    final rows = await db.searchMessagesFts(query, roomId: roomId, limit: limit);
    return rows.map(QuestDriftMappers.messageFromRow).toList();
  }

  // ── Feed Video helpers (Mux metadata only) ────────────────────────────────

  /// Caches a batch of feed videos keyed by videoId, capped at 100 entries.
  Future<void> cacheFeedVideos(List<CachedFeedVideo> videos) async {
    await db.transaction(() async {
      for (final v in videos) {
        _feedVideosCache[v.videoId] = v;
        await db
            .into(db.feedVideos)
            .insertOnConflictUpdate(QuestDriftMappers.feedToCompanion(v));
      }
      if (_feedVideosCache.length > 100) {
        final sorted = _feedVideosCache.values.toList()
          ..sort((a, b) => a.cachedAt.compareTo(b.cachedAt));
        final excess = _feedVideosCache.length - 100;
        final toRemove = sorted.take(excess).map((v) => v.videoId).toList();
        for (final id in toRemove) {
          _feedVideosCache.remove(id);
        }
        await (db.delete(db.feedVideos)..where((t) => t.videoId.isIn(toRemove)))
            .go();
      }
    });
  }

  List<CachedFeedVideo> getCachedFeedVideos({int limit = 15}) {
    final all = _feedVideosCache.values.toList()
      ..sort((a, b) => b.cachedAt.compareTo(a.cachedAt));
    return all.take(limit).toList();
  }

  List<String> getSeenVideoIds() {
    return _feedVideosCache.values
        .where((v) => v.hasSeen)
        .map((v) => v.videoId)
        .take(200)
        .toList();
  }

  Future<void> markVideoSeen(String videoId) async {
    final cached = _feedVideosCache[videoId];
    if (cached != null) {
      cached.hasSeen = true;
      await (db.update(db.feedVideos)..where((t) => t.videoId.equals(videoId)))
          .write(const FeedVideosCompanion(hasSeen: Value(true)));
    }
  }

  Future<void> incrementLikeCount(String videoId) async {
    final cached = _feedVideosCache[videoId];
    if (cached != null) {
      cached.likeCount++;
      await (db.update(db.feedVideos)..where((t) => t.videoId.equals(videoId)))
          .write(FeedVideosCompanion(likeCount: Value(cached.likeCount)));
    }
  }

  Future<void> decrementLikeCount(String videoId) async {
    final cached = _feedVideosCache[videoId];
    if (cached != null) {
      cached.likeCount = cached.likeCount > 0 ? cached.likeCount - 1 : 0;
      await (db.update(db.feedVideos)..where((t) => t.videoId.equals(videoId)))
          .write(FeedVideosCompanion(likeCount: Value(cached.likeCount)));
    }
  }

  Future<void> clearFeedVideoCache() async {
    _feedVideosCache.clear();
    await db.delete(db.feedVideos).go();
  }

  // ── Member profile helpers ────────────────────────────────────────────────

  CachedMemberProfile? getCachedProfile(String userId) => _profilesCache[userId];

  Future<void> cacheProfile(CachedMemberProfile profile) async {
    _profilesCache[profile.userId] = profile;
    await db
        .into(db.memberProfiles)
        .insertOnConflictUpdate(QuestDriftMappers.profileToCompanion(profile));
  }

  // ── Story helpers ─────────────────────────────────────────────────────────

  CachedStory? getCachedStory(String storyId) => _storiesCache[storyId];

  List<CachedStory> getCachedStories() {
    final list = _storiesCache.values.where((s) => !s.isExpired).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  List<CachedStory> getValidStories() => getCachedStories();

  Future<void> cacheStories(List<CachedStory> stories) async {
    await pruneExpiredStories();
    await db.transaction(() async {
      for (final s in stories) {
        if (!s.isExpired) {
          _storiesCache[s.storyId] = s;
          await db
              .into(db.stories)
              .insertOnConflictUpdate(QuestDriftMappers.storyToCompanion(s));
        }
      }
    });
  }

  Future<void> markStorySeen(String storyId) async {
    final cached = _storiesCache[storyId];
    if (cached != null) {
      cached.isSeen = true;
      await (db.update(db.stories)..where((t) => t.storyId.equals(storyId)))
          .write(const StoriesCompanion(isSeen: Value(true)));
    }
  }

  /// Updates only `localMediaPath` for a prefetched story without altering `isSeen`.
  Future<void> updateStoryLocalMediaPath(
    String storyId,
    String localPath,
  ) async {
    final cached = _storiesCache[storyId];
    if (cached != null) {
      cached.localMediaPath = localPath;
    }
    await (db.update(db.stories)..where((t) => t.storyId.equals(storyId)))
        .write(StoriesCompanion(localMediaPath: Value(localPath)));
  }

  /// Copies the sender's uploaded story file to `Quest/Media/.Stories/` (with `.nomedia`)
  /// so they never have to re-download their own story within its 24h TTL.
  Future<String?> persistSenderStoryMedia(
    String storyId,
    String sourcePath,
  ) async {
    if (kIsWeb || sourcePath.isEmpty || sourcePath.startsWith('http')) {
      return null;
    }
    try {
      final src = File(sourcePath);
      if (!await src.exists()) return null;

      Directory mediaDir;
      if (directories != null) {
        await directories!.ensureInitialized();
        mediaDir = directories!.storiesDir;
      } else {
        final supportDir = await getApplicationSupportDirectory();
        mediaDir = Directory(p.join(supportDir.path, 'story_media'));
      }
      if (!await mediaDir.exists()) {
        await mediaDir.create(recursive: true);
      }

      final dotIdx = sourcePath.lastIndexOf('.');
      final ext = dotIdx != -1 ? sourcePath.substring(dotIdx) : '.mp4';
      final safeId = storyId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final destPath = p.join(mediaDir.path, '$safeId$ext');
      if (src.path != destPath) {
        await src.copy(destPath);
      }
      return destPath;
    } catch (_) {
      return null;
    }
  }

  Future<void> _deleteLocalFileIfExists(String? path) async {
    if (kIsWeb || path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  Future<void> deleteStoryFromCache(String storyId) async {
    final existing = _storiesCache.remove(storyId);
    await _deleteLocalFileIfExists(existing?.localMediaPath);
    await (db.delete(db.stories)..where((t) => t.storyId.equals(storyId))).go();
  }

  Future<void> pruneExpiredStories() async {
    final expired = _storiesCache.values.where((s) => s.isExpired).toList();
    for (final s in expired) {
      await _deleteLocalFileIfExists(s.localMediaPath);
      _storiesCache.remove(s.storyId);
    }
    final expiredIds = expired.map((s) => s.storyId).toList();
    if (expiredIds.isNotEmpty) {
      await (db.delete(db.stories)..where((t) => t.storyId.isIn(expiredIds)))
          .go();
    }
  }

  Future<void> clearStoryCache() async {
    for (final s in _storiesCache.values) {
      await _deleteLocalFileIfExists(s.localMediaPath);
    }
    _storiesCache.clear();
    await db.delete(db.stories).go();
  }

  /// Wipes all user-session caches when signing out or switching accounts.
  Future<void> clearUserSessionData() async {
    for (final s in _storiesCache.values) {
      await _deleteLocalFileIfExists(s.localMediaPath);
    }
    _chatRoomsCache.clear();
    _chatMessagesCache.clear();
    _storiesCache.clear();
    _profilesCache.clear();
    _feedVideosCache.clear();

    await db.transaction(() async {
      await db.delete(db.chatRooms).go();
      await db.delete(db.chatMessages).go();
      await db.delete(db.stories).go();
      await db.delete(db.memberProfiles).go();
      await db.delete(db.feedVideos).go();
      await db.delete(db.mediaRefs).go();
      await db.delete(db.mediaIndex).go();
    });

    // Clear active local backups so the next user on this device cannot restore
    // the previous account's SQLite snapshot or settings JSON.
    if (!kIsWeb && directories != null && directories!.isInitialized) {
      await _deleteLocalFileIfExists(
        p.join(directories!.databasesDir.path, 'queststore.db'),
      );
      await _deleteLocalFileIfExists(
        p.join(directories!.backupsDir.path, 'settings_backup.json'),
      );
    }

    _chatRoomsChanged.add(null);
    _chatMessagesChanged.add(null);
  }

  Future<void> dispose() async {
    await _chatRoomsChanged.close();
    await _chatMessagesChanged.close();
    await db.close();
  }
}