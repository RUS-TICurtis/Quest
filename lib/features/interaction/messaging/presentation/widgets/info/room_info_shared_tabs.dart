import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/models/local_chat_message.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/core/widgets/flat_section.dart';
import 'package:quest/features/interaction/messaging/data/models/room_participant.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/admin/member_role_sheet.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/media/telegram_media_gallery_viewer.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Sticky 44dp underline TabBar header delegate for `NestedScrollView`.
class StickyTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;

  StickyTabBarDelegate(this.tabBar);

  @override
  double get minExtent => 44.5;

  @override
  double get maxExtent => 44.5;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: context.colors.surface,
      child: Column(
        children: [
          SizedBox(height: 44, child: tabBar),
          const FlatHairlineDivider(),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant StickyTabBarDelegate oldDelegate) =>
      oldDelegate.tabBar != tabBar;
}

/// Shared messages loaded via hybrid strategy:
/// 1) Immediate read from local Drift cache (`getMessagesForRoom`).
/// 2) Background refresh from Supabase `chat_messages` merged by message ID.
class RoomSharedContent {
  final List<LocalChatMessage> media;
  final List<LocalChatMessage> files;
  final List<LocalChatMessage> links;
  final List<LocalChatMessage> voice;
  final List<LocalChatMessage> gifs;

  const RoomSharedContent({
    this.media = const [],
    this.files = const [],
    this.links = const [],
    this.voice = const [],
    this.gifs = const [],
  });

  static final RegExp _urlRegex = RegExp(r'https?://\S+', caseSensitive: false);

  static RoomSharedContent categorize(List<LocalChatMessage> messages) {
    final media = <LocalChatMessage>[];
    final files = <LocalChatMessage>[];
    final links = <LocalChatMessage>[];
    final voice = <LocalChatMessage>[];
    final gifs = <LocalChatMessage>[];

    for (final m in messages) {
      final type = m.type.toLowerCase();
      if (type == 'image' || type == 'video' || type == 'roundvideo') {
        media.add(m);
      } else if (type == 'file') {
        files.add(m);
      } else if (type == 'voice' || type == 'voicenote') {
        voice.add(m);
      } else if (type == 'gif' || type == 'sticker') {
        gifs.add(m);
      } else if (type == 'linkpreview' || _urlRegex.hasMatch(m.text)) {
        links.add(m);
      }
    }
    return RoomSharedContent(
      media: media,
      files: files,
      links: links,
      voice: voice,
      gifs: gifs,
    );
  }

  static Future<List<LocalChatMessage>> loadHybrid(
    LocalDatabaseService localDb,
    String roomId,
  ) async {
    final local = localDb.getMessagesForRoom(roomId);
    final byId = <String, LocalChatMessage>{
      for (final m in local) m.messageId: m,
    };
    try {
      final rows = await Supabase.instance.client
          .from('chat_messages')
          .select('id, text, type, mediaUrl, fileName, fileSize, "createdAt"')
          .eq('roomId', roomId)
          .order('createdAt', ascending: false)
          .limit(200);
      for (final raw in (rows as List)) {
        final map = Map<String, dynamic>.from(raw);
        final id = map['id'] as String?;
        if (id == null || byId.containsKey(id)) continue;
        byId[id] = LocalChatMessage(
          messageId: id,
          roomId: roomId,
          text: map['text'] as String? ?? '',
          senderId: '',
          createdAt: map['createdAt'] as String? ?? '',
          type: map['type'] as String? ?? 'text',
          mediaUrl: map['mediaUrl'] as String?,
          fileName: map['fileName'] as String?,
          fileSize: (map['fileSize'] as num?)?.toInt(),
          isPending: false,
        );
      }
    } catch (e) {
      debugPrint('[RoomSharedContent] background refresh skipped: $e');
    }
    final list = byId.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }
}

/// Members tab list (60dp flat rows, role badge, admin role sheet trigger).
class RoomMembersTab extends StatelessWidget {
  final String roomId;
  final List<RoomParticipant> participants;
  final bool isLoading;
  final bool isAdmin;
  final String? currentUserId;
  final VoidCallback onRolesChanged;

  const RoomMembersTab({
    super.key,
    required this.roomId,
    required this.participants,
    required this.isLoading,
    required this.isAdmin,
    required this.currentUserId,
    required this.onRolesChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (isLoading) {
      return Center(child: CircularProgressIndicator(color: colors.questBlue));
    }
    if (participants.isEmpty) {
      return _emptyState(context, LucideIcons.users, 'No members loaded yet');
    }

    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 32),
      itemCount: participants.length,
      separatorBuilder: (_, _) => const FlatHairlineDivider(indent: 72),
      itemBuilder: (context, i) {
        final p = participants[i];
        final isMe = p.userId == currentUserId;
        final role = p.role?.toLowerCase();
        final isLeader = role == 'creator' || role == 'admin';

        return ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          leading: AppAvatar(
            name: p.name,
            avatarUrl: p.avatarUrl,
            radius: 21,
            fontSize: 15,
          ),
          title: Text(
            isMe ? '${p.name} (You)' : p.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
          subtitle: Text(
            (p.username != null && p.username!.isNotEmpty)
                ? '@${p.username}'
                : 'last seen recently',
            style: TextStyle(color: colors.textMuted, fontSize: 12.5),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isLeader)
                Text(
                  role == 'creator' ? 'owner' : 'admin',
                  style: TextStyle(
                    color: colors.questBlue,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (isAdmin && !isMe) ...[
                const SizedBox(width: 6),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(LucideIcons.shield,
                      size: 16, color: colors.textMuted),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: colors.surface,
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(20),
                        ),
                      ),
                      builder: (_) => MemberRoleSheet(
                        roomId: roomId,
                        userId: p.userId,
                        displayName: p.name,
                        currentRole: (role == 'admin' || role == 'banned')
                            ? role!
                            : 'member',
                        onSaved: onRolesChanged,
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
          onTap: isMe
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  context.push('/profile/${p.userId}');
                },
        );
      },
    );
  }
}

/// Edge-to-edge 3-column square media grid (`1.5dp` spacing, zero outer margin).
class RoomMediaGridTab extends StatelessWidget {
  final List<LocalChatMessage> items;
  final String emptyLabel;
  final IconData emptyIcon;

  const RoomMediaGridTab({
    super.key,
    required this.items,
    required this.emptyLabel,
    required this.emptyIcon,
  });

  @override
  Widget build(BuildContext context) {
    final valid = items
        .where((m) => m.mediaUrl != null && m.mediaUrl!.trim().isNotEmpty)
        .toList();
    if (valid.isEmpty) {
      return _emptyState(context, emptyIcon, emptyLabel);
    }

    return GridView.builder(
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 1.5,
        mainAxisSpacing: 1.5,
      ),
      itemCount: valid.length,
      itemBuilder: (context, i) {
        final item = valid[i];
        final isVideo = item.type.toLowerCase().contains('video');
        return GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            final galleryEntries = valid
                .map(
                  (m) => SharedMediaEntry(
                    id: m.messageId,
                    url: m.mediaUrl!,
                    isVideo: m.type.toLowerCase().contains('video'),
                    caption: m.text.trim().isNotEmpty ? m.text.trim() : null,
                  ),
                )
                .toList();
            TelegramMediaGalleryViewer.open(
              context,
              items: galleryEntries,
              initialIndex: i,
              roomId: item.roomId,
            );
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
            CachedNetworkImage(
              memCacheWidth: 360,
              imageUrl: item.mediaUrl!,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => Container(
                color: context.colors.surface,
                child: Icon(LucideIcons.imageOff,
                    color: context.colors.textMuted, size: 22),
              ),
            ),
            if (isVideo)
              Positioned(
                left: 6,
                bottom: 6,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.play, size: 10, color: Colors.white),
                      SizedBox(width: 2),
                      Text(
                        'Video',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        );
      },
    );
  }
}

/// Flat list tab for Files, Links, and Voice messages.
class RoomMessageListTab extends StatelessWidget {
  final List<LocalChatMessage> items;
  final IconData icon;
  final String emptyLabel;
  final String Function(LocalChatMessage) titleBuilder;
  final String Function(LocalChatMessage) subtitleBuilder;

  const RoomMessageListTab({
    super.key,
    required this.items,
    required this.icon,
    required this.emptyLabel,
    required this.titleBuilder,
    required this.subtitleBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (items.isEmpty) {
      return _emptyState(context, icon, emptyLabel);
    }

    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 32),
      itemCount: items.length,
      separatorBuilder: (_, _) => const FlatHairlineDivider(indent: 72),
      itemBuilder: (context, i) {
        final item = items[i];
        return ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: colors.questBlue.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: colors.questBlue, size: 20),
          ),
          title: Text(
            titleBuilder(item),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          subtitle: Text(
            subtitleBuilder(item),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: colors.textMuted, fontSize: 12.5),
          ),
        );
      },
    );
  }
}

Widget _emptyState(BuildContext context, IconData icon, String label) {
  final colors = context.colors;
  return Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 32, color: colors.textMuted.withValues(alpha: 0.7)),
        const SizedBox(height: 8),
        Text(label, style: TextStyle(color: colors.textMuted, fontSize: 13.5)),
      ],
    ),
  );
}
