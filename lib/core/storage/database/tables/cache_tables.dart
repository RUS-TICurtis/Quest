import 'package:drift/drift.dart';

/// Lightweight Mux & feed metadata cache (never stores video binaries).
@TableIndex(name: 'idx_feed_videos_cached_at', columns: {#cachedAt})
class FeedVideos extends Table {
  TextColumn get videoId => text()();
  TextColumn get videoUrl => text()();
  TextColumn get muxPlaybackId => text().nullable()();
  TextColumn get thumbnailUrl => text().nullable()();
  TextColumn get localThumbnailPath => text().nullable()();
  TextColumn get title => text().nullable()();
  TextColumn get description => text().nullable()();
  IntColumn get viewCount => integer().withDefault(const Constant(0))();
  IntColumn get likeCount => integer().withDefault(const Constant(0))();
  IntColumn get commentCount => integer().withDefault(const Constant(0))();
  IntColumn get shareCount => integer().withDefault(const Constant(0))();
  TextColumn get creatorUsername => text().nullable()();
  TextColumn get creatorAvatarUrl => text().nullable()();
  TextColumn get creatorId => text().nullable()();
  RealColumn get engagementScore => real().withDefault(const Constant(0.0))();
  IntColumn get durationSeconds => integer().withDefault(const Constant(0))();
  RealColumn get aspectRatio => real().nullable()();
  IntColumn get watchProgressMs => integer().withDefault(const Constant(0))();
  DateTimeColumn get cachedAt => dateTime()();
  BoolColumn get hasSeen => boolean().withDefault(const Constant(false))();
  TextColumn get overlayItemsJson => text().withDefault(const Constant('[]'))();

  @override
  Set<Column> get primaryKey => {videoId};
}

/// Member profile stale-while-revalidate cache (15-min TTL enforced by callers).
class MemberProfiles extends Table {
  TextColumn get userId => text()();
  TextColumn get name => text()();
  TextColumn get username => text().nullable()();
  TextColumn get avatarUrl => text().nullable()();
  TextColumn get bio => text().nullable()();
  TextColumn get initials => text().nullable()();
  IntColumn get level => integer().withDefault(const Constant(1))();
  IntColumn get currentXp => integer().withDefault(const Constant(0))();
  IntColumn get xpToNextLevel => integer().withDefault(const Constant(100))();
  IntColumn get streak => integer().withDefault(const Constant(0))();
  TextColumn get archetypesJson => text().withDefault(const Constant('[]'))();
  TextColumn get badgesJson => text().withDefault(const Constant('[]'))();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {userId};
}

/// Story 24-hour TTL cache linked to local sender/viewed media in `Quest/Media/.Stories/`.
@TableIndex(name: 'idx_stories_expires_at', columns: {#expiresAt})
class Stories extends Table {
  TextColumn get storyId => text()();
  TextColumn get authorName => text()();
  TextColumn get communityName => text().nullable()();
  TextColumn get caption => text().nullable()();
  TextColumn get authorAvatar => text().nullable()();
  TextColumn get mediaUrl => text().nullable()();
  TextColumn get muxPlaybackId => text().nullable()();
  TextColumn get userId => text().nullable()();
  BoolColumn get isSeen => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get expiresAt => dateTime()();
  DateTimeColumn get cachedAt => dateTime()();
  TextColumn get localMediaPath => text().nullable()();
  TextColumn get overlayItemsJson => text().withDefault(const Constant('[]'))();

  @override
  Set<Column> get primaryKey => {storyId};
}
