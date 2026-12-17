import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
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
  Future<void> init() async {
    final rooms = await db.select(db.chatRooms).get();
    _chatRoomsCache
      ..clear()
      ..addEntries(rooms.map((r) => MapEntry(r.roomId, _roomFromRow(r))));

    final messages = await db.select(db.chatMessages).get();
    _chatMessagesCache
      ..clear()
      ..addEntries(messages.map((m) => MapEntry(m.messageId, _messageFromRow(m))));

    final videos = await db.select(db.feedVideos).get();
    _feedVideosCache
      ..clear()
      ..addEntries(videos.map((v) => MapEntry(v.videoId, _feedFromRow(v))));

    final profiles = await db.select(db.memberProfiles).get();
    _profilesCache
      ..clear()
      ..addEntries(profiles.map((pr) => MapEntry(pr.userId, _profileFromRow(pr))));

    final stories = await db.select(db.stories).get();
    _storiesCache
      ..clear()
      ..addEntries(stories.map((s) => MapEntry(s.storyId, _storyFromRow(s))));
  }

  // ── Chat Room helpers ─────────────────────────────────────────────────────

  Iterable<LocalChatRoom> get allChatRooms => _chatRoomsCache.values;

  bool containsChatRoom(String roomId) => _chatRoomsCache.containsKey(roomId);

  LocalChatRoom? getChatRoom(String roomId) => _chatRoomsCache[roomId];

  Future<void> putChatRoom(LocalChatRoom room) async {
    _chatRoomsCache[room.roomId] = room;
    await db.into(db.chatRooms).insertOnConflictUpdate(_roomToCompanion(room));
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
        .insertOnConflictUpdate(_messageToCompanion(message));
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
    return rows.map(_messageFromRow).toList();
  }

  /// Instant SQLite FTS5 full-text keyword search across local chat messages.
  Future<List<LocalChatMessage>> searchMessagesFts(
    String query, {
    String? roomId,
    int limit = 50,
  }) async {
    final rows = await db.searchMessagesFts(query, roomId: roomId, limit: limit);
    return rows.map(_messageFromRow).toList();
  }

  // ── Feed Video helpers (Mux metadata only) ────────────────────────────────

  /// Caches a batch of feed videos keyed by videoId, capped at 100 entries.
  Future<void> cacheFeedVideos(List<CachedFeedVideo> videos) async {
    await db.transaction(() async {
      for (final v in videos) {
        _feedVideosCache[v.videoId] = v;
        await db
            .into(db.feedVideos)
            .insertOnConflictUpdate(_feedToCompanion(v));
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
        .insertOnConflictUpdate(_profileToCompanion(profile));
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
          await db.into(db.stories).insertOnConflictUpdate(_storyToCompanion(s));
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
    });

    _chatRoomsChanged.add(null);
    _chatMessagesChanged.add(null);
  }

  Future<void> dispose() async {
    await _chatRoomsChanged.close();
    await _chatMessagesChanged.close();
    await db.close();
  }

  // ── Drift Row <-> Model Mappers ───────────────────────────────────────────

  LocalChatRoom _roomFromRow(ChatRoom r) => LocalChatRoom(
        roomId: r.roomId,
        name: r.name,
        lastMessageText: r.lastMessageText,
        lastMessageTime: r.lastMessageTime,
        unreadCount: r.unreadCount,
        isAiCoach: r.isAiCoach,
        roomType: r.roomType,
        avatarUrl: r.avatarUrl,
        userHandle: r.userHandle,
        otherUserId: r.otherUserId,
        memberCount: r.memberCount,
        isArchived: r.isArchived,
        draftText: r.draftText,
        currentUserRole: r.currentUserRole,
      );

  ChatRoomsCompanion _roomToCompanion(LocalChatRoom r) => ChatRoomsCompanion(
        roomId: Value(r.roomId),
        name: Value(r.name),
        lastMessageText: Value(r.lastMessageText),
        lastMessageTime: Value(r.lastMessageTime),
        unreadCount: Value(r.unreadCount),
        isAiCoach: Value(r.isAiCoach),
        roomType: Value(r.roomType),
        avatarUrl: Value(r.avatarUrl),
        userHandle: Value(r.userHandle),
        otherUserId: Value(r.otherUserId),
        memberCount: Value(r.memberCount),
        isArchived: Value(r.isArchived),
        draftText: Value(r.draftText),
        currentUserRole: Value(r.currentUserRole),
      );

  LocalChatMessage _messageFromRow(ChatMessage m) => LocalChatMessage(
        messageId: m.messageId,
        roomId: m.roomId,
        text: m.textContent,
        senderId: m.senderId,
        createdAt: m.createdAt,
        type: m.type,
        isPending: m.isPending,
        mediaUrl: m.mediaUrl,
        localMediaPath: m.localMediaPath,
        mediaSha256: m.mediaSha256,
        fileName: m.fileName,
        fileSize: m.fileSize,
        linkTitle: m.linkTitle,
        linkSubtitle: m.linkSubtitle,
        linkTargetRoute: m.linkTargetRoute,
        metadataJson: m.metadataJson,
        isFailed: m.isFailed,
      );

  ChatMessagesCompanion _messageToCompanion(LocalChatMessage m) =>
      ChatMessagesCompanion(
        messageId: Value(m.messageId),
        roomId: Value(m.roomId),
        textContent: Value(m.text),
        senderId: Value(m.senderId),
        createdAt: Value(m.createdAt),
        type: Value(m.type),
        isPending: Value(m.isPending),
        mediaUrl: Value(m.mediaUrl),
        localMediaPath: Value(m.localMediaPath),
        mediaSha256: Value(m.mediaSha256),
        fileName: Value(m.fileName),
        fileSize: Value(m.fileSize),
        linkTitle: Value(m.linkTitle),
        linkSubtitle: Value(m.linkSubtitle),
        linkTargetRoute: Value(m.linkTargetRoute),
        metadataJson: Value(m.metadataJson),
        isFailed: Value(m.isFailed),
      );

  CachedFeedVideo _feedFromRow(FeedVideo v) => CachedFeedVideo(
        videoId: v.videoId,
        videoUrl: v.videoUrl,
        muxPlaybackId: v.muxPlaybackId,
        thumbnailUrl: v.thumbnailUrl,
        localThumbnailPath: v.localThumbnailPath,
        title: v.title,
        description: v.description,
        viewCount: v.viewCount,
        likeCount: v.likeCount,
        commentCount: v.commentCount,
        shareCount: v.shareCount,
        creatorUsername: v.creatorUsername,
        creatorAvatarUrl: v.creatorAvatarUrl,
        creatorId: v.creatorId,
        engagementScore: v.engagementScore,
        durationSeconds: v.durationSeconds,
        aspectRatio: v.aspectRatio,
        watchProgressMs: v.watchProgressMs,
        cachedAt: v.cachedAt,
        hasSeen: v.hasSeen,
      );

  FeedVideosCompanion _feedToCompanion(CachedFeedVideo v) =>
      FeedVideosCompanion(
        videoId: Value(v.videoId),
        videoUrl: Value(v.videoUrl),
        muxPlaybackId: Value(v.muxPlaybackId),
        thumbnailUrl: Value(v.thumbnailUrl),
        localThumbnailPath: Value(v.localThumbnailPath),
        title: Value(v.title),
        description: Value(v.description),
        viewCount: Value(v.viewCount),
        likeCount: Value(v.likeCount),
        commentCount: Value(v.commentCount),
        shareCount: Value(v.shareCount),
        creatorUsername: Value(v.creatorUsername),
        creatorAvatarUrl: Value(v.creatorAvatarUrl),
        creatorId: Value(v.creatorId),
        engagementScore: Value(v.engagementScore),
        durationSeconds: Value(v.durationSeconds),
        aspectRatio: Value(v.aspectRatio),
        watchProgressMs: Value(v.watchProgressMs),
        cachedAt: Value(v.cachedAt),
        hasSeen: Value(v.hasSeen),
      );

  CachedMemberProfile _profileFromRow(MemberProfile pr) => CachedMemberProfile(
        userId: pr.userId,
        name: pr.name,
        username: pr.username,
        avatarUrl: pr.avatarUrl,
        bio: pr.bio,
        initials: pr.initials,
        level: pr.level,
        currentXp: pr.currentXp,
        xpToNextLevel: pr.xpToNextLevel,
        streak: pr.streak,
        archetypesJson: pr.archetypesJson,
        badgesJson: pr.badgesJson,
        cachedAt: pr.cachedAt,
      );

  MemberProfilesCompanion _profileToCompanion(CachedMemberProfile pr) =>
      MemberProfilesCompanion(
        userId: Value(pr.userId),
        name: Value(pr.name),
        username: Value(pr.username),
        avatarUrl: Value(pr.avatarUrl),
        bio: Value(pr.bio),
        initials: Value(pr.initials),
        level: Value(pr.level),
        currentXp: Value(pr.currentXp),
        xpToNextLevel: Value(pr.xpToNextLevel),
        streak: Value(pr.streak),
        archetypesJson: Value(pr.archetypesJson),
        badgesJson: Value(pr.badgesJson),
        cachedAt: Value(pr.cachedAt),
      );

  CachedStory _storyFromRow(Story s) => CachedStory(
        storyId: s.storyId,
        authorName: s.authorName,
        communityName: s.communityName,
        caption: s.caption,
        authorAvatar: s.authorAvatar,
        mediaUrl: s.mediaUrl,
        muxPlaybackId: s.muxPlaybackId,
        userId: s.userId,
        isSeen: s.isSeen,
        createdAt: s.createdAt,
        expiresAt: s.expiresAt,
        cachedAt: s.cachedAt,
        localMediaPath: s.localMediaPath,
      );

  StoriesCompanion _storyToCompanion(CachedStory s) => StoriesCompanion(
        storyId: Value(s.storyId),
        authorName: Value(s.authorName),
        communityName: Value(s.communityName),
        caption: Value(s.caption),
        authorAvatar: Value(s.authorAvatar),
        mediaUrl: Value(s.mediaUrl),
        muxPlaybackId: Value(s.muxPlaybackId),
        userId: Value(s.userId),
        isSeen: Value(s.isSeen),
        createdAt: Value(s.createdAt),
        expiresAt: Value(s.expiresAt),
        cachedAt: Value(s.cachedAt),
        localMediaPath: Value(s.localMediaPath),
      );
}
