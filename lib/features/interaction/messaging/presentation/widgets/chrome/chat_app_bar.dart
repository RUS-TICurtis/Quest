import 'package:quest/core/widgets/app_avatar.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

class ChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  final ChatThread thread;
  final bool isAi;
  final bool isSearching;
  final TextEditingController searchController;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onCloseSearch;
  final bool isSelectionMode;
  final Set<String> selectedMessageIds;
  final VoidCallback onCloseSelection;
  final VoidCallback onForwardSelected;
  final VoidCallback onDeleteSelected;
  final VoidCallback onSearchPressed;
  final VoidCallback onCallPressed;
  final VoidCallback? onVideoCallPressed;
  final VoidCallback onMutePressed;
  final VoidCallback onClearHistoryPressed;
  final VoidCallback onDeleteChatPressed;
  final VoidCallback? onInfoPressed;
  final VoidCallback? onCortexHistoryPressed;
  final VoidCallback? onCortexNewChatPressed;
  final bool isPeerTyping;
  final bool embedded;

  const ChatAppBar({
    super.key,
    required this.thread,
    required this.isAi,
    required this.isSearching,
    required this.searchController,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onCloseSearch,
    required this.isSelectionMode,
    required this.selectedMessageIds,
    required this.onCloseSelection,
    required this.onForwardSelected,
    required this.onDeleteSelected,
    required this.onSearchPressed,
    required this.onCallPressed,
    this.onVideoCallPressed,
    required this.onMutePressed,
    required this.onClearHistoryPressed,
    required this.onDeleteChatPressed,
    this.onInfoPressed,
    this.onCortexHistoryPressed,
    this.onCortexNewChatPressed,
    this.isPeerTyping = false,
    this.embedded = false,
  });

  void _handleProfileOrInfoTap(BuildContext context) {
    HapticFeedback.lightImpact();
    if (isAi) {
      if (onInfoPressed != null) {
        onInfoPressed!.call();
      } else {
        context.push('/connect/ai_coach/profile?fromChat=true');
      }
      return;
    }
    if (!thread.isGroup &&
        !thread.isChannel &&
        thread.otherUserId != null &&
        thread.otherUserId!.isNotEmpty) {
      context.push('/profile/${thread.otherUserId}?fromChat=true');
      return;
    }
    if (onInfoPressed != null) {
      onInfoPressed!.call();
      return;
    }
    final colors = context.colors;
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text(
          thread.title,
          style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (thread.isGroup || thread.isChannel)
              Text(
                thread.memberCount != null
                    ? '${thread.isChannel ? "Channel" : "Group"} • ${thread.memberCount} members'
                    : (thread.isChannel ? 'Channel' : 'Group'),
                style: TextStyle(color: colors.textSecondary, fontSize: 14),
              )
            else if (thread.userHandle != null && thread.userHandle!.isNotEmpty)
              Text(
                thread.userHandle!,
                style: TextStyle(color: colors.textSecondary, fontSize: 14),
              ),
            if (thread.subtitle.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                thread.subtitle,
                style: TextStyle(color: colors.textMuted, fontSize: 13),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text('Close', style: TextStyle(color: colors.questBlue)),
          ),
        ],
      ),
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final primaryColor = colors.questBlue;

    if (isSearching) {
      return AppBar(
        backgroundColor: colors.surface,
        elevation: 1,
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
          onPressed: onCloseSearch,
        ),
        title: TextField(
          controller: searchController,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          style: TextStyle(color: colors.textPrimary, fontSize: 16),
          cursorColor: primaryColor,
          decoration: InputDecoration(
            hintText: 'Search in chat...',
            hintStyle: TextStyle(color: colors.textMuted, fontSize: 15),
            border: InputBorder.none,
          ),
          onChanged: onSearchChanged,
        ),
        actions: [
          if (searchQuery.isNotEmpty)
            IconButton(
              tooltip: 'Close',
              icon: Icon(LucideIcons.x, color: colors.textSecondary),
              onPressed: () {
                searchController.clear();
                onSearchChanged('');
              },
            ),
        ],
      );
    }

    if (isSelectionMode) {
      return AppBar(
        backgroundColor: colors.surface,
        elevation: 1,
        leading: IconButton(
          tooltip: 'Close',
          icon: Icon(LucideIcons.x, color: colors.textPrimary),
          onPressed: onCloseSelection,
        ),
        title: Text(
          '${selectedMessageIds.length} selected',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Delete',
            icon: Icon(LucideIcons.forward, color: colors.textPrimary),
            onPressed: onForwardSelected,
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(
              LucideIcons.trash2,
              color: AppColors.crimson,
            ),
            onPressed: onDeleteSelected,
          ),
        ],
      );
    }

    final isPocket = thread.id == 'pocket' || thread.id == 'saved_messages';
    final avatarColor = isAi
        ? primaryColor
        : (isPocket ? primaryColor : colors.auroraPurple);
    String statusSubtitle = thread.isOnline
        ? 'online'
        : thread.isAway
            ? 'away'
            : (thread.lastSeenText ?? 'offline');
    if (isPocket) {
      statusSubtitle = 'Private space';
    } else if (isAi) {
      statusSubtitle = 'bot';
    } else if (isPeerTyping) {
      statusSubtitle = 'typing...';
    } else if (thread.isGroup) {
      statusSubtitle = thread.memberCount != null
          ? '${thread.memberCount} members'
          : 'Group';
    } else if (thread.isChannel) {
      statusSubtitle = thread.memberCount != null
          ? '${thread.memberCount} subscribers'
          : 'Channel';
    }

    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0.5,
      automaticallyImplyLeading: !embedded,
      leadingWidth: embedded ? 0 : 40,
      leading: embedded
          ? null
          : IconButton(
              tooltip: 'Back',
              padding: const EdgeInsets.only(left: 8),
              icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
              onPressed: () {
                HapticFeedback.lightImpact();
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/connect');
                }
              },
            ),
      title: InkWell(
        onTap: () => _handleProfileOrInfoTap(context),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Stack(
                children: [
                  CircleAvatar(
                    radius: 19,
                    backgroundColor: avatarColor.withValues(alpha: 0.25),
                    backgroundImage: thread.avatarUrl != null
                        ? AppAvatar.cachedImageProvider(thread.avatarUrl!)
                        : null,
                    child: thread.avatarUrl == null
                        ? (isAi
                            ? Icon(
                                LucideIcons.sparkles,
                                color: avatarColor,
                                size: 20,
                              )
                            : (isPocket
                                ? Icon(
                                    LucideIcons.bookmark,
                                    color: avatarColor,
                                    size: 19,
                                  )
                                : Text(
                                    thread.name.isNotEmpty ? thread.name[0] : 'Q',
                                    style: TextStyle(
                                      color: avatarColor,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  )))
                        : null,
                  ),
                  if (thread.isOnline || isAi)
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: isAi ? primaryColor : AppColors.emerald,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: colors.surface,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            thread.name,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isAi || thread.isChannel) ...[
                          const SizedBox(width: 4),
                          Icon(
                            LucideIcons.badgeCheck,
                            color: primaryColor,
                            size: 14,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      statusSubtitle,
                      style: TextStyle(
                        color: (isPeerTyping ||
                                thread.isOnline ||
                                thread.isAway ||
                                isAi)
                            ? primaryColor
                            : colors.textMuted,
                        fontSize: 12,
                        fontWeight: (isPeerTyping || thread.isOnline || isAi)
                            ? FontWeight.w500
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (isAi && onCortexHistoryPressed != null)
          IconButton(
            icon: Icon(LucideIcons.history, color: colors.textPrimary, size: 20),
            tooltip: 'Cortex history',
            onPressed: () {
              HapticFeedback.lightImpact();
              onCortexHistoryPressed!();
            },
          ),
        if (isAi && onCortexNewChatPressed != null)
          IconButton(
            icon: Icon(LucideIcons.squarePen, color: colors.textPrimary, size: 20),
            tooltip: 'New Cortex chat',
            onPressed: () {
              HapticFeedback.lightImpact();
              onCortexNewChatPressed!();
            },
          ),
        if (!isAi)
          IconButton(
            icon: Icon(LucideIcons.search, color: colors.textPrimary),
            tooltip: 'Search in chat',
            onPressed: () {
              HapticFeedback.lightImpact();
              onSearchPressed();
            },
          ),
        if (!isAi &&
            !thread.isChannel &&
            (thread.isGroup || (thread.otherUserId?.isNotEmpty ?? false))) ...[
          IconButton(
            icon: Icon(LucideIcons.phone, color: colors.textPrimary, size: 20),
            tooltip: thread.isGroup ? 'Group call' : 'Voice call',
            onPressed: () {
              HapticFeedback.lightImpact();
              onCallPressed();
            },
          ),
          if (!thread.isGroup && onVideoCallPressed != null)
            IconButton(
              icon: Icon(LucideIcons.video, color: colors.textPrimary, size: 21),
              tooltip: 'Video call',
              onPressed: () {
                HapticFeedback.lightImpact();
                onVideoCallPressed!();
              },
            ),
        ],
        PopupMenuButton<String>(
          icon: Icon(LucideIcons.ellipsisVertical, color: colors.textPrimary),
          color: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          onSelected: (val) {
            HapticFeedback.lightImpact();
            if (val == 'NewChat') {
              onCortexNewChatPressed?.call();
            } else if (val == 'History') {
              onCortexHistoryPressed?.call();
            } else if (val == 'Profile') {
              _handleProfileOrInfoTap(context);
            } else if (val == 'Mute') {
              onMutePressed();
            } else if (val == 'Clear') {
              onClearHistoryPressed();
            } else if (val == 'Delete') {
              onDeleteChatPressed();
            }
          },
          itemBuilder: (context) => [
            if (isAi && onCortexNewChatPressed != null)
              PopupMenuItem(
                value: 'NewChat',
                child: Text(
                  'New chat',
                  style: TextStyle(color: colors.textPrimary),
                ),
              ),
            if (isAi && onCortexHistoryPressed != null)
              PopupMenuItem(
                value: 'History',
                child: Text(
                  'Chat history',
                  style: TextStyle(color: colors.textPrimary),
                ),
              ),
            PopupMenuItem(
              value: 'Profile',
              child: Text(
                isAi
                    ? 'AI Coach info'
                    : (thread.isGroup || thread.isChannel)
                    ? 'Room info'
                    : 'View profile',
                style: TextStyle(color: colors.textPrimary),
              ),
            ),
            PopupMenuItem(
              value: 'Mute',
              child: Text(
                thread.isMuted ? 'Unmute notifications' : 'Mute notifications',
                style: TextStyle(color: colors.textPrimary),
              ),
            ),
            PopupMenuItem(
              value: 'Clear',
              child: Text(
                'Clear history',
                style: TextStyle(color: colors.textPrimary),
              ),
            ),
            if (!isAi)
              const PopupMenuItem(
                value: 'Delete',
                child: Text(
                  'Delete chat',
                  style: TextStyle(color: AppColors.crimson),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
