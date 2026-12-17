import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/presentation/screens/chat_screen.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/archived_chats_banner.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';

class MessagesScreen extends ConsumerStatefulWidget {
  final int categoryIndex;

  const MessagesScreen({super.key, this.categoryIndex = 0});

  @override
  ConsumerState<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends ConsumerState<MessagesScreen> {
  String _searchQuery = '';
  String? _selectedThreadId;
  String? _selectedRecipientName;

  @override
  Widget build(BuildContext context) {
    final chatStateAsync = ref.watch(chatProvider);
    final chatState = chatStateAsync.value;

    if (chatState == null) {
      return Scaffold(
        backgroundColor: context.colors.background,
        body: Center(
          child: CircularProgressIndicator(color: context.colors.questBlue),
        ),
      );
    }

    final archivedThreads =
        chatState.threads.where((t) => t.isArchived).toList();

    // Category filtering (archived threads live in ArchivedChatsBanner)
    final categoryFiltered = chatState.threads.where((t) {
      if (t.isArchived) return false;
      switch (widget.categoryIndex) {
        case 1: // Direct
          return !t.isGroup && !t.isChannel && !t.isAiCoach;
        case 2: // Groups
          return t.isGroup;
        case 3: // Channels
          return t.isChannel;
        case 4: // Bots
          return t.isAiCoach;
        case 0: // All
        default:
          return true;
      }
    }).toList();

    // Search filtering
    final filteredThreads = categoryFiltered.where((t) {
      final q = _searchQuery.toLowerCase();
      if (q.isEmpty) return true;
      return t.name.toLowerCase().contains(q) ||
          t.lastMessage.toLowerCase().contains(q);
    }).toList();

    // Sort: pinned first, then by time
    filteredThreads.sort((a, b) {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      return 0;
    });

    final listPane = Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                color: context.colors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: context.colors.border),
              ),
              child: TextField(
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: context.colors.textPrimary, fontSize: 14),
                cursorColor: context.colors.questBlue,
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val;
                  });
                },
                decoration: InputDecoration(
                  hintText: 'Search chats, channels and messages...',
                  hintStyle: TextStyle(color: context.colors.textMuted, fontSize: 13),
                  prefixIcon: Icon(
                    LucideIcons.search,
                    color: context.colors.textMuted,
                    size: 20,
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),

          // Archived Chats Banner + Chat List or Baseline Empty State
          if (widget.categoryIndex == 0 &&
              _searchQuery.isEmpty &&
              archivedThreads.isNotEmpty)
            ArchivedChatsBanner(
              archivedThreads: archivedThreads,
              onTap: () => context.push('/connect/archived'),
            ),
          Expanded(
            child: filteredThreads.isEmpty &&
                    (widget.categoryIndex != 0 || archivedThreads.isEmpty)
                ? _buildEmptyState(context)
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: filteredThreads.length,
                    separatorBuilder: (_, _) => Divider(
                      color: context.colors.border,
                      height: 1,
                      indent: 74,
                    ),
                    itemBuilder: (context, i) {
                      final thread = filteredThreads[i];
                      return _chatTile(context, thread);
                    },
                  ),
          ),
        ],
      );

    final listPaneWithFabs = Stack(
      children: [
        listPane,
        Positioned(
          right: 12,
          bottom: 14,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FloatingActionButton.small(
                heroTag: 'ai_coach',
                backgroundColor: context.colors.questBlue,
                elevation: 3,
                onPressed: () {
                  HapticFeedback.lightImpact();
                  context.push('/connect/ai_coach');
                },
                child: const Icon(
                  LucideIcons.sparkles,
                  color: Colors.white,
                  size: 18,
                ),
              ),
              const SizedBox(height: 8),
              FloatingActionButton.small(
                heroTag: 'new_message',
                backgroundColor: context.colors.questBlue,
                elevation: 3,
                onPressed: () {
                  HapticFeedback.lightImpact();
                  context.push('/connect/new_message');
                },
                child: const Icon(
                  LucideIcons.pencil,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final isWide = MediaQuery.of(context).size.width >= 860;
    if (!isWide) {
      return Scaffold(
        backgroundColor: context.colors.background,
        body: listPaneWithFabs,
      );
    }

    return Scaffold(
      backgroundColor: context.colors.background,
      body: Row(
        children: [
          SizedBox(width: 340, child: listPaneWithFabs),
          VerticalDivider(width: 1, color: context.colors.border),
          Expanded(
            child: _selectedThreadId != null
                ? ChatScreen(
                    key: ValueKey(_selectedThreadId),
                    threadId: _selectedThreadId!,
                    recipientName: _selectedRecipientName,
                    embedded: true,
                  )
                : Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: context.colors.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: context.colors.border),
                      ),
                      child: Text(
                        'Select a chat to start messaging',
                        style: TextStyle(
                          color: context.colors.textSecondary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final isSearching = _searchQuery.isNotEmpty;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: context.colors.questBlue.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isSearching
                    ? LucideIcons.searchX
                    : LucideIcons.messageCircle,
                size: 36,
                color: context.colors.questBlue,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              isSearching ? 'No Matching Conversations' : 'No Conversations Yet',
              style: TextStyle(
                color: context.colors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isSearching
                  ? 'Try searching with a different term or username.'
                  : 'Connect with local builders, join active communities, or scan the radar to initiate direct connections.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.colors.textMuted,
                fontSize: 14,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            if (!isSearching)
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.questBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  context.push('/connect/user_discovery');
                },
                icon: const Icon(LucideIcons.userSearch, size: 18),
                label: const Text(
                  'Find People',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chatTile(BuildContext context, ChatThread thread) {
    final isUnread = thread.unreadCount > 0;
    final isAi = thread.isAiGuide;
    final avatarColor = isAi
        ? context.colors.questBlue
        : const Color(0xFF6C5CE7);

    // Determine if last message was sent by me
    final lastMsg = thread.messages.isNotEmpty ? thread.messages.last : null;
    final isOutgoing = lastMsg?.isMe ?? false;

    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        if (MediaQuery.of(context).size.width >= 860) { setState(() { _selectedThreadId = thread.id; _selectedRecipientName = thread.name; }); } else { context.push('/connect/${thread.id}'); }
      },
      onLongPress: () {
        HapticFeedback.mediumImpact();
        _showThreadOptions(context, thread);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            // Circular Avatar with online pip
            AppAvatar(
              name: thread.name,
              avatarUrl: thread.avatarUrl,
              radius: 25,
              backgroundColor: isAi ? avatarColor.withValues(alpha: 0.2) : null,
              foregroundColor: isAi ? avatarColor : null,
              isOnline: thread.isOnline || isAi,
              showOnlineBadge: thread.isOnline || isAi,
            ),

            const SizedBox(width: 12),

            // Content Column
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Row 1: Name + Status Badges + Timestamp
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          thread.name,
                          style: TextStyle(
                            color: context.colors.textPrimary,
                            fontSize: 15.5,
                            fontWeight: isUnread
                                ? FontWeight.w700
                                : FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!thread.isGroup &&
                          !thread.isChannel &&
                          !isAi &&
                          thread.userHandle != null &&
                          thread.userHandle!.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '@${thread.userHandle!}',
                            style: TextStyle(
                              color: context.colors.textMuted,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      if (isAi || thread.isChannel) ...[
                        const SizedBox(width: 4),
                        Icon(
                          LucideIcons.badgeCheck,
                          color: context.colors.questBlue,
                          size: 14,
                        ),
                      ],
                      if (thread.isMuted) ...[
                        const SizedBox(width: 4),
                        Icon(
                          LucideIcons.volumeX,
                          color: context.colors.textMuted,
                          size: 14,
                        ),
                      ],
                      const Spacer(),
                      Text(
                        thread.time,
                        style: TextStyle(
                          color: isUnread
                              ? context.colors.questBlue
                              : context.colors.textMuted,
                          fontSize: 12,
                          fontWeight: isUnread
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 4),

                  // Row 2: Draft preview OR Status Checkmarks + Message Snippet + Unread Badge / Pin Icon
                  Row(
                    children: [
                      if (thread.draftText != null &&
                          thread.draftText!.trim().isNotEmpty)
                        Expanded(
                          child: RichText(
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            text: TextSpan(
                              children: [
                                TextSpan(
                                  text: 'Draft: ',
                                  style: TextStyle(
                                    color: context.colors.crimson,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                TextSpan(
                                  text: thread.draftText!.trim(),
                                  style: TextStyle(
                                    color: context.colors.textMuted,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else ...[
                        if (isOutgoing) ...[
                          _buildReceiptIcon(context, lastMsg?.status),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            thread.lastMessage,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isUnread
                                  ? context.colors.textPrimary
                                  : context.colors.textMuted,
                              fontSize: 13.5,
                              fontWeight: isUnread
                                  ? FontWeight.w500
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      ],
                      if (isUnread) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: context.colors.questBlue,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${thread.unreadCount}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ] else if (thread.isPinned) ...[
                        const SizedBox(width: 8),
                        Icon(
                          LucideIcons.pin,
                          color: context.colors.textMuted,
                          size: 16,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReceiptIcon(BuildContext context, MessageStatus? status) {
    switch (status) {
      case MessageStatus.pending:
        return Icon(
          LucideIcons.clock,
          color: context.colors.textMuted,
          size: 14,
        );
      case MessageStatus.sent:
        return Icon(
          LucideIcons.check,
          color: context.colors.textMuted,
          size: 16,
        );
      case MessageStatus.delivered:
        return Icon(
          LucideIcons.checkCheck,
          color: context.colors.textMuted,
          size: 16,
        );
      case MessageStatus.error:
        return Icon(
          LucideIcons.circleAlert,
          color: context.colors.crimson,
          size: 15,
        );
      case MessageStatus.read:
      case null:
        return Icon(
          LucideIcons.checkCheck,
          color: context.colors.questBlue,
          size: 16,
        );
    }
  }

  void _showThreadOptions(BuildContext context, ChatThread thread) {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(
                  thread.isPinned ? LucideIcons.pin : LucideIcons.pin,
                  color: context.colors.questBlue,
                ),
                title: Text(
                  thread.isPinned ? 'Unpin from top' : 'Pin to top',
                  style: TextStyle(color: context.colors.textPrimary),
                ),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(ctx);
                  ref.read(chatProvider.notifier).togglePinThread(thread.id);
                },
              ),
              ListTile(
                leading: Icon(
                  thread.isMuted
                      ? LucideIcons.bellRing
                      : LucideIcons.volumeX,
                  color: context.colors.textPrimary,
                ),
                title: Text(
                  thread.isMuted ? 'Unmute notifications' : 'Mute notifications',
                  style: TextStyle(color: context.colors.textPrimary),
                ),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(ctx);
                  ref.read(chatProvider.notifier).toggleMuteThread(thread.id);
                },
              ),
              ListTile(
                leading: Icon(
                  thread.unreadCount > 0
                      ? LucideIcons.mailCheck
                      : LucideIcons.mail,
                  color: context.colors.textPrimary,
                ),
                title: Text(
                  thread.unreadCount > 0 ? 'Mark as read' : 'Mark as unread',
                  style: TextStyle(color: context.colors.textPrimary),
                ),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(ctx);
                  if (thread.unreadCount > 0) {
                    ref.read(chatProvider.notifier).markThreadRead(thread.id);
                  } else {
                    ref.read(chatProvider.notifier).markThreadUnread(thread.id);
                  }
                },
              ),
              ListTile(
                leading: Icon(
                  thread.isArchived
                      ? LucideIcons.archiveRestore
                      : LucideIcons.archive,
                  color: context.colors.textPrimary,
                ),
                title: Text(
                  thread.isArchived ? 'Unarchive chat' : 'Archive chat',
                  style: TextStyle(color: context.colors.textPrimary),
                ),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(ctx);
                  ref
                      .read(chatProvider.notifier)
                      .toggleArchiveThread(thread.id);
                },
              ),
              ListTile(
                leading: Icon(
                  LucideIcons.trash2,
                  color: context.colors.crimson,
                ),
                title: Text(
                  'Delete chat',
                  style: TextStyle(color: context.colors.crimson),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _confirmDeleteThread(context, thread);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _confirmDeleteThread(BuildContext context, ChatThread thread) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: context.colors.surface,
        title: Text(
          'Delete conversation?',
          style: TextStyle(color: context.colors.textPrimary),
        ),
        content: Text(
          'Are you sure you want to delete this chat with ${thread.name}? This will remove all messages from your device.',
          style: TextStyle(color: context.colors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('Cancel', style: TextStyle(color: context.colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.crimson,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              HapticFeedback.heavyImpact();
              Navigator.pop(dialogCtx);
              ref.read(chatProvider.notifier).deleteThread(thread.id);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
