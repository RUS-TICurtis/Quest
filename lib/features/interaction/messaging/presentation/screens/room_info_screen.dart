import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/models/room_participant.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/media_visibility_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Dedicated room details screen for group chats and channels.
class RoomInfoScreen extends ConsumerWidget {
  final String roomId;

  const RoomInfoScreen({super.key, required this.roomId});

  Future<void> _confirmClearLocalHistory(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text(
          'Clear Cached Messages?',
          style: TextStyle(color: colors.textPrimary),
        ),
        content: Text(
          'This removes cached messages on this device. Messages on the server may re-sync if you remain in this room.',
          style: TextStyle(color: colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: colors.crimson),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Clear', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      HapticFeedback.heavyImpact();
      await ref.read(chatProvider.notifier).clearHistory(roomId);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Local chat history cleared')),
        );
      }
    }
  }

  Future<void> _confirmLeaveRoom(
    BuildContext context,
    WidgetRef ref,
    bool isChannel,
  ) async {
    final colors = context.colors;
    final label = isChannel ? 'Channel' : 'Group';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text(
          'Leave $label?',
          style: TextStyle(color: colors.textPrimary),
        ),
        content: Text(
          'You will be removed from this ${label.toLowerCase()} and its local messages will be cleared.',
          style: TextStyle(color: colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: colors.crimson),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(
              'Leave $label',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      HapticFeedback.heavyImpact();
      await ref.read(chatProvider.notifier).deleteThread(roomId);
      if (context.mounted) {
        context.go('/connect');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final thread = ref.watch(chatProvider).value?.getThreadById(roomId);
    final participantsAsync = ref.watch(roomParticipantsProvider(roomId));
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;

    final roomName = thread?.title ?? 'Room Info';
    final isChannel = thread?.isChannel ?? false;
    final typeLabel = isChannel ? 'Channel' : 'Group';
    final realCount = participantsAsync.value?.length ?? thread?.memberCount;
    final countText = realCount != null
        ? '$realCount ${isChannel ? (realCount == 1 ? 'subscriber' : 'subscribers') : (realCount == 1 ? 'member' : 'members')}'
        : typeLabel;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        title: Text(
          '$typeLabel Info',
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: IconButton(
          icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
          onPressed: () {
            HapticFeedback.lightImpact();
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/connect/$roomId');
            }
          },
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _buildHeaderCard(colors, thread, roomName, typeLabel, countText),
          const SizedBox(height: 16),
          _buildQuickActionsCard(context, ref, colors, thread, isChannel),
          const SizedBox(height: 20),
          Text(
            isChannel ? 'SUBSCRIBERS' : 'MEMBERS',
            style: TextStyle(
              color: colors.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          _buildParticipantsList(
            context,
            colors,
            participantsAsync,
            currentUserId,
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderCard(
    AppColorsExtension colors,
    ChatThread? thread,
    String roomName,
    String typeLabel,
    String countText,
  ) {
    final handle = thread?.userHandle;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          AppAvatar(
            avatarUrl: thread?.avatarUrl,
            name: roomName,
            radius: 30,
            fontSize: 22,
            backgroundColor: colors.auroraPurple.withValues(alpha: 0.2),
            foregroundColor: colors.auroraPurple,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  roomName,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  (handle != null && handle.isNotEmpty)
                      ? '@$handle • $countText'
                      : '$typeLabel • $countText',
                  style: TextStyle(color: colors.textMuted, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionsCard(
    BuildContext context,
    WidgetRef ref,
    AppColorsExtension colors,
    ChatThread? thread,
    bool isChannel,
  ) {
    final isMuted = thread?.isMuted ?? false;
    return Container(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          ListTile(
            leading: Icon(
              isMuted ? LucideIcons.bell : LucideIcons.bellOff,
              color: colors.questBlue,
              size: 20,
            ),
            title: Text(
              isMuted ? 'Unmute Notifications' : 'Mute Notifications',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            onTap: () {
              HapticFeedback.selectionClick();
              ref.read(chatProvider.notifier).toggleMuteThread(roomId);
            },
          ),
          Divider(height: 1, color: colors.border),
          ListTile(
            leading: Icon(LucideIcons.search, color: colors.questBlue, size: 20),
            title: Text(
              'Search in Chat',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            onTap: () {
              HapticFeedback.lightImpact();
              context.pop('search');
            },
          ),
          Divider(height: 1, color: colors.border),
          ListTile(
            leading: Icon(LucideIcons.image, color: colors.questBlue, size: 20),
            title: Text(
              'Media Visibility',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              _mediaVisibilityLabel(
                ref.read(localStorageServiceProvider).getRoomMediaVisibility(roomId),
              ),
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
            trailing: Icon(LucideIcons.chevronRight, color: colors.textMuted, size: 18),
            onTap: () async {
              HapticFeedback.lightImpact();
              await MediaVisibilitySheet.show(context, roomId: roomId);
            },
          ),
          Divider(height: 1, color: colors.border),
          ListTile(
            leading: Icon(LucideIcons.eraser, color: colors.textSecondary, size: 20),
            title: Text(
              'Clear Local History',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            onTap: () => _confirmClearLocalHistory(context, ref),
          ),
          Divider(height: 1, color: colors.border),
          ListTile(
            leading: Icon(LucideIcons.logOut, color: colors.crimson, size: 20),
            title: Text(
              isChannel ? 'Leave Channel' : 'Leave Group',
              style: TextStyle(
                color: colors.crimson,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            onTap: () => _confirmLeaveRoom(context, ref, isChannel),
          ),
        ],
      ),
    );
  }

  Widget _buildParticipantsList(
    BuildContext context,
    AppColorsExtension colors,
    AsyncValue<List<RoomParticipant>> participantsAsync,
    String? currentUserId,
  ) {
    return participantsAsync.when(
      loading: () => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: CircularProgressIndicator(color: colors.questBlue),
        ),
      ),
      error: (_, _) => _buildEmptyParticipants(
        colors,
        'Could not load participant list.',
      ),
      data: (participants) {
        if (participants.isEmpty) {
          return _buildEmptyParticipants(
            colors,
            'No participant details available.',
          );
        }
        return Container(
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            children: [
              for (int i = 0; i < participants.length; i++) ...[
                if (i > 0) Divider(height: 1, color: colors.border),
                _buildParticipantTile(
                  context,
                  colors,
                  participants[i],
                  participants[i].userId == currentUserId,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildParticipantTile(
    BuildContext context,
    AppColorsExtension colors,
    RoomParticipant participant,
    bool isMe,
  ) {
    final role = participant.role?.toLowerCase();
    final isLeader = role == 'creator' || role == 'admin';
    return ListTile(
      leading: AppAvatar(
        avatarUrl: participant.avatarUrl,
        name: participant.name,
        radius: 18,
        fontSize: 14,
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              isMe ? '${participant.name} (You)' : participant.name,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isLeader) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: colors.questBlue.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                role == 'creator' ? 'Creator' : 'Admin',
                style: TextStyle(
                  color: colors.questBlue,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: (participant.username != null && participant.username!.isNotEmpty)
          ? Text(
              '@${participant.username}',
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            )
          : null,
      trailing: isMe
          ? null
          : Icon(LucideIcons.chevronRight, size: 16, color: colors.textMuted),
      onTap: isMe
          ? null
          : () {
              HapticFeedback.lightImpact();
              context.push('/profile/${participant.userId}');
            },
    );
  }

  String _mediaVisibilityLabel(String mode) {
    switch (mode) {
      case 'show':
        return 'Show in Gallery';
      case 'hide':
        return 'Hidden from Gallery (Private)';
      default:
        return 'Default (Follows global setting)';
    }
  }

  Widget _buildEmptyParticipants(AppColorsExtension colors, String message) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Text(
        message,
        style: TextStyle(color: colors.textMuted, fontSize: 13),
      ),
    );
  }
}
