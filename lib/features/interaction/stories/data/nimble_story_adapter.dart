import 'package:nimble_story_designer/nimble_story_designer.dart' as nimble;
import 'package:quest/features/interaction/stories/data/stories_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Pure adapter decoupling Quest's `StoryItem` & Supabase backend from
/// `nimble_story_designer`'s `StoryGroup` / `StoryPost` models.
class NimbleStoryAdapter {
  const NimbleStoryAdapter._();

  /// Converts a list of Quest [StoryItem]s into grouped [nimble.StoryGroup]s.
  static List<nimble.StoryGroup> toStoryGroups(
    List<StoryItem> items, {
    required String ownUserId,
  }) {
    final byAuthor = <String, List<StoryItem>>{};
    for (final item in items) {
      final key = (item.authorId != null && item.authorId!.isNotEmpty)
          ? item.authorId!
          : item.authorName.toLowerCase();
      byAuthor.putIfAbsent(key, () => []).add(item);
    }

    final groups = <nimble.StoryGroup>[];
    for (final entry in byAuthor.entries) {
      final authorStories = entry.value;
      if (authorStories.isEmpty) continue;
      final first = authorStories.first;
      final userId = first.authorId ?? entry.key;
      final isOwn = first.isMe || (ownUserId.isNotEmpty && userId == ownUserId);

      final posts = authorStories.map((s) {
        final createdAt = s.createdAt ?? DateTime.now();
        final resolvedUrl = (s.content != null && s.content!.startsWith('http'))
            ? s.content
            : (s.videoUrl != null && s.videoUrl!.startsWith('http')
                ? s.videoUrl
                : null);
        final nimbleType = switch (s.mediaType) {
          StoryMediaType.text => 'text',
          _ => resolvedUrl != null || s.localMediaPath != null
              ? 'image'
              : 'text',
        };

        return nimble.StoryPost(
          id: s.id,
          userId: userId,
          type: nimbleType,
          url: resolvedUrl,
          localFilePath: s.localMediaPath,
          data: s.caption.isNotEmpty ? {'text': s.caption} : null,
          viewCount: s.viewsCount,
          expiresAt: createdAt.add(const Duration(hours: 24)),
          createdAt: createdAt,
          userName: s.authorName,
          userUsername: s.authorName.toLowerCase().replaceAll(' ', '_'),
          userAvatar: s.authorAvatar,
          hasViewed: s.isSeen,
        );
      }).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

      groups.add(
        nimble.StoryGroup.fromStories(
          userId: userId,
          userName: first.authorName,
          userUsername: first.authorName.toLowerCase().replaceAll(' ', '_'),
          userAvatar: first.authorAvatar,
          isOwn: isOwn,
          stories: posts,
        ),
      );
    }
    return groups;
  }

  /// Searches Quest profiles for `@mentions` and profile cards inside
  /// `nimble.StoryCreatorScreen`.
  static Future<List<Map<String, dynamic>>> searchProfiles(String query) async {
    try {
      final clean = query.trim();
      final client = Supabase.instance.client;
      final res = clean.isEmpty
          ? await client
              .from('profiles')
              .select('id, name, username, avatar_url')
              .order('name', ascending: true)
              .limit(20)
          : await client
              .from('profiles')
              .select('id, name, username, avatar_url')
              .or('name.ilike.%$clean%,username.ilike.%$clean%')
              .limit(20);

      return (res as List).map((raw) {
        final row = Map<String, dynamic>.from(raw as Map);
        return {
          'mysqlId': row['id']?.toString() ?? '',
          'name': row['name']?.toString() ?? 'Explorer',
          'username': row['username']?.toString() ?? '',
          'avatarUrl': row['avatar_url']?.toString(),
        };
      }).toList();
    } catch (_) {
      return const [];
    }
  }
}
