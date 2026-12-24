import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:quest/features/interaction/messaging/presentation/chat_v2/chat_v2_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/presentation/screens/chat_screen.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/archived_chats_banner.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_folder_tab_bar.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/telegram_chat_list_tile.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart';
import 'package:quest/features/interaction/stories/presentation/widgets/stories_list_view.dart';
import 'package:quest/features/interaction/stories/presentation/widgets/story_viewer_modal_v2.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class MessagesScreen extends ConsumerStatefulWidget {
  final int categoryIndex;
  final bool showSearchBar;
  final Widget? desktopListHeader;

  const MessagesScreen({
    super.key,
    this.categoryIndex = 1,
    this.showSearchBar = false,
    this.desktopListHeader,
  });

  @override
  ConsumerState<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends ConsumerState<MessagesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _folderTabController;
  late final PageController _folderPageController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String? _selectedThreadId;
  String? _selectedRecipientName;

  @override
  void initState() {
    super.initState();
    final initial = widget.categoryIndex.clamp(0, ChatFolder.values.length - 1);
    _folderTabController = TabController(
      length: ChatFolder.values.length,
      vsync: this,
      initialIndex: initial,
    );
    _folderPageController = PageController(initialPage: initial);
    _folderTabController.addListener(() {
      if (!_folderTabController.indexIsChanging &&
          _folderPageController.hasClients &&
          _folderPageController.page?.round() != _folderTabController.index) {
        _folderPageController.animateToPage(
          _folderTabController.index,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant MessagesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.showSearchBar && oldWidget.showSearchBar && _searchQuery.isNotEmpty) {
      _searchController.clear();
      setState(() => _searchQuery = '');
    }
  }

  @override
  void dispose() {
    _folderTabController.dispose();
    _folderPageController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chatStateAsync = ref.watch(chatProvider);
    final chatState = chatStateAsync.value;
    final allStories = ref.watch(storiesProvider).value ?? const <StoryItem>[];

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

    // Map authorId/name -> their active stories for avatar ring tap-to-view
    final storiesByAuthor = <String, List<StoryItem>>{};
    for (final s in allStories) {
      if (s.isMe) continue;
      if (s.authorId != null && s.authorId!.isNotEmpty) {
        storiesByAuthor.putIfAbsent(s.authorId!, () => []).add(s);
      }
      storiesByAuthor.putIfAbsent(s.authorName.toLowerCase(), () => []).add(s);
    }

    final listPane = Column(
      children: [
        // Collapsible Inline Search Bar (toggled from Connect AppBar)
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: widget.showSearchBar
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                  child: Container(
                    height: 40,
                    decoration: BoxDecoration(
                      color: context.colors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: context.colors.border),
                    ),
                    child: TextField(
                      controller: _searchController,
                      autofocus: true,
                      textCapitalization: TextCapitalization.sentences,
                      style: TextStyle(
                        color: context.colors.textPrimary,
                        fontSize: 14,
                      ),
                      cursorColor: context.colors.questBlue,
                      onChanged: (val) => setState(() => _searchQuery = val),
                      decoration: InputDecoration(
                        hintText: 'Search chats, channels and messages…',
                        hintStyle: TextStyle(
                          color: context.colors.textMuted,
                          fontSize: 13,
                        ),
                        prefixIcon: Icon(
                          LucideIcons.search,
                          color: context.colors.textMuted,
                          size: 18,
                        ),
                        border: InputBorder.none,
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),

        // Telegram-style Pinned Folder TabBar with unread-chat pills
        ChatFolderTabBar(
          controller: _folderTabController,
          threads: chatState.threads,
        ),

        // Synchronized Swipeable Folder PageView
        Expanded(
          child: PageView.builder(
            controller: _folderPageController,
            itemCount: ChatFolder.values.length,
            onPageChanged: (idx) {
              if (_folderTabController.index != idx) {
                _folderTabController.animateTo(idx);
              }
            },
            itemBuilder: (context, folderIdx) {
              final folder = ChatFolder.values[folderIdx];
              if (folder == ChatFolder.stories) {
                return StoriesListView(
                  allStories: allStories,
                  searchQuery: _searchQuery,
                  onOpenCreator: () => context.push('/create'),
                );
              }
              final folderThreads = chatState.threads.where((t) {
                if (!folder.matches(t)) return false;
                final q = _searchQuery.toLowerCase();
                if (q.isEmpty) return true;
                return t.name.toLowerCase().contains(q) ||
                    t.lastMessage.toLowerCase().contains(q);
              }).toList()
                ..sort((a, b) {
                  if (a.isPinned && !b.isPinned) return -1;
                  if (!a.isPinned && b.isPinned) return 1;
                  return 0;
                });

              final showArchiveBanner = folder == ChatFolder.all &&
                  _searchQuery.isEmpty &&
                  archivedThreads.isNotEmpty;

              if (folderThreads.isEmpty && !showArchiveBanner) {
                return _buildEmptyState(context);
              }

              return ListView.separated(
                padding: const EdgeInsets.only(top: 2, bottom: 90),
                itemCount:
                    folderThreads.length + (showArchiveBanner ? 1 : 0),
                separatorBuilder: (_, _) => Divider(
                  color: context.colors.border.withValues(alpha: 0.45),
                  height: 1,
                  indent: 80,
                ),
                itemBuilder: (context, i) {
                  if (showArchiveBanner && i == 0) {
                    return ArchivedChatsBanner(
                      archivedThreads: archivedThreads,
                      onTap: () => context.push('/connect/archived'),
                    );
                  }
                  final thread =
                      folderThreads[i - (showArchiveBanner ? 1 : 0)];
                  final contactStories = (thread.otherUserId != null
                          ? storiesByAuthor[thread.otherUserId!]
                          : null) ??
                      storiesByAuthor[thread.name.toLowerCase()];
                  final hasUnviewedStory = contactStories != null &&
                      contactStories.any((s) => !s.isSeen);

                  return Consumer(
                    builder: (context, tileRef, _) {
                      final isTyping =
                          tileRef.watch(isPeerTypingProvider(thread.id)).value ??
                              false;
                      return TelegramChatListTile(
                        thread: thread,
                        isSelected: _selectedThreadId == thread.id,
                        isTyping: isTyping,
                        hasUnviewedStory: hasUnviewedStory,
                        onAvatarStoryTap: contactStories != null
                            ? () => StoryViewerModalV2.show(
                                  context,
                                  customStories: contactStories,
                                  initialIndex: 0,
                                )
                            : null,
                        onTap: () {
                          if (MediaQuery.of(context).size.width >= 860) {
                            setState(() {
                              _selectedThreadId = thread.id;
                              _selectedRecipientName = thread.name;
                            });
                          } else {
                            final useV2 = kDebugMode &&
                                ref.read(chatV2EnabledProvider);
                            context.push(
                              useV2
                                  ? '/connect/v2/${thread.id}'
                                  : '/connect/${thread.id}',
                            );
                          }
                        },
                        onLongPress: () => _showThreadOptions(context, thread),
                        onSwipeRightTogglePin: () => ref
                            .read(chatProvider.notifier)
                            .togglePinThread(thread.id),
                        onSwipeLeftToggleMute: () => ref
                            .read(chatProvider.notifier)
                            .toggleMuteThread(thread.id),
                      );
                    },
                  );
                },
              );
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
                child: Image.asset(
                  'assets/images/cortex_mascot.png',
                  width: 24,
                  height: 24,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 8),
              Builder(
                builder: (context) {
                  final isStoriesTab =
                      ChatFolder.values[_folderTabController.index] ==
                          ChatFolder.stories;
                  return FloatingActionButton.small(
                    heroTag: 'new_message',
                    tooltip: isStoriesTab ? 'New story' : 'New chat',
                    backgroundColor: context.colors.questBlue,
                    elevation: 3,
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      context.push(
                        isStoriesTab ? '/create' : '/connect/new_message',
                      );
                    },
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.82, end: 1.0)
                              .animate(anim),
                          child: child,
                        ),
                      ),
                      child: Icon(
                        isStoriesTab
                            ? LucideIcons.camera
                            : LucideIcons.pencil,
                        key: ValueKey(isStoriesTab ? 'story_cam' : 'chat_pen'),
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  );
                },
              ),
              if (kDebugMode) ...[
                const SizedBox(height: 10),
                FloatingActionButton.small(
                  heroTag: 'chat_v2_debug_toggle',
                  tooltip: 'Toggle Chat Engine v2',
                  backgroundColor: ref.watch(chatV2EnabledProvider)
                      ? context.colors.emerald
                      : context.colors.surface,
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    ref.read(chatV2EnabledProvider.notifier).toggle();
                  },
                  child: Text(
                    ref.watch(chatV2EnabledProvider) ? 'V2' : 'V1',
                    style: TextStyle(
                      color: ref.watch(chatV2EnabledProvider)
                          ? Colors.white
                          : context.colors.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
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
          SizedBox(
            width: 340,
            child: Column(
              children: [
                if (widget.desktopListHeader != null) widget.desktopListHeader!,
                Expanded(child: listPaneWithFabs),
              ],
            ),
          ),
          VerticalDivider(
            width: 1,
            thickness: 1,
            color: context.colors.border,
          ),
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
