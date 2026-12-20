import 'package:drift/drift.dart';
import 'package:quest/core/storage/database/quest_database.dart';
import 'package:quest/core/storage/models/cached_feed_video.dart';
import 'package:quest/core/storage/models/cached_member_profile.dart';
import 'package:quest/core/storage/models/cached_story.dart';
import 'package:quest/core/storage/models/local_chat_message.dart';
import 'package:quest/core/storage/models/local_chat_room.dart';

/// Stateless Drift Row <-> Plain Dart Model mappers for [QuestDatabase].
abstract final class QuestDriftMappers {
  static LocalChatRoom roomFromRow(ChatRoom r) => LocalChatRoom(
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

  static ChatRoomsCompanion roomToCompanion(LocalChatRoom r) =>
      ChatRoomsCompanion(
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

  static LocalChatMessage messageFromRow(ChatMessage m) => LocalChatMessage(
        messageId: m.messageId,
        clientId: m.clientId,
        roomId: m.roomId,
        text: m.textContent,
        senderId: m.senderId,
        createdAt: m.createdAt,
        type: m.type,
        isPending: m.isPending,
        mediaUrl: m.mediaUrl,
        localMediaPath: m.localMediaPath,
        mediaSha256: m.mediaSha256,
        transferStatus: m.transferStatus,
        fileName: m.fileName,
        fileSize: m.fileSize,
        linkTitle: m.linkTitle,
        linkSubtitle: m.linkSubtitle,
        linkTargetRoute: m.linkTargetRoute,
        metadataJson: m.metadataJson,
        isFailed: m.isFailed,
      );

  static ChatMessagesCompanion messageToCompanion(LocalChatMessage m) =>
      ChatMessagesCompanion(
        messageId: Value(m.messageId),
        clientId: Value(m.clientId),
        roomId: Value(m.roomId),
        textContent: Value(m.text),
        senderId: Value(m.senderId),
        createdAt: Value(m.createdAt),
        type: Value(m.type),
        isPending: Value(m.isPending),
        mediaUrl: Value(m.mediaUrl),
        localMediaPath: Value(m.localMediaPath),
        mediaSha256: Value(m.mediaSha256),
        transferStatus: Value(m.transferStatus),
        fileName: Value(m.fileName),
        fileSize: Value(m.fileSize),
        linkTitle: Value(m.linkTitle),
        linkSubtitle: Value(m.linkSubtitle),
        linkTargetRoute: Value(m.linkTargetRoute),
        metadataJson: Value(m.metadataJson),
        isFailed: Value(m.isFailed),
      );

  static CachedFeedVideo feedFromRow(FeedVideo v) => CachedFeedVideo(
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
        overlayItemsJson: v.overlayItemsJson,
      );

  static FeedVideosCompanion feedToCompanion(CachedFeedVideo v) =>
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
        overlayItemsJson: Value(v.overlayItemsJson),
      );

  static CachedMemberProfile profileFromRow(MemberProfile pr) =>
      CachedMemberProfile(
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

  static MemberProfilesCompanion profileToCompanion(CachedMemberProfile pr) =>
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

  static CachedStory storyFromRow(Story s) => CachedStory(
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
        overlayItemsJson: s.overlayItemsJson,
      );

  static StoriesCompanion storyToCompanion(CachedStory s) => StoriesCompanion(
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
        overlayItemsJson: Value(s.overlayItemsJson),
      );
}
