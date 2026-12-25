import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/domain/chat_deletion_pipeline.dart';
import 'package:quest/features/interaction/messaging/presentation/screens/chat_screen.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/archived_chats_banner.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_folder_tab_bar.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_list_selection_bar.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_peek_preview_modal.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/messages_list_overlays.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/telegram_chat_list_tile.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/undo_countdown_snackbar.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/delete_chat_dialog.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart';
import 'package:quest/features/interaction/stories/presentation/widgets/stories_list_view.dart';
import 'package:quest/features/interaction/stories/presentation/widgets/story_viewer_modal_v2.dart';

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
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final TabController _folderTabController;
  late final PageController _folderPageController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String? _selectedThreadId;
  String? _selectedRecipientName;
  final Set<String> _multiSelectedIds = <String>{};
  bool _archiveBannerHidden = false;

  bool get _isMultiSelectMode => _multiSelectedIds.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _archiveBannerHidden =
        ref.read(localStorageServiceProvider).isArchiveBannerHidden();
    final initial = widget.categoryIndex.clamp(0, ChatFolder.values.length - 1);
    _folderTabController = TabController(
      length: ChatFolder.values.length,
      vsync: this,
      initialIndex: initial,
    );
    _folderPageController = PageController(initialPage: initial);
    _folderPageController.addListener(() {
      if (!_folderTabController.indexIsChanging &&
          _folderPageController.hasClients &&
          _folderPageController.page?.round() != _folderTabController.index) {
        _folderTabController.animateTo(_folderPageController.page!.round());
      }
    });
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
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      ref.read(chatDeletionPipelineProvider.notifier).flushAllPending();
    }
  }

  @override
  void didUpdateWidget(covariant MessagesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.showSearchBar &&
        oldWidget.showSearchBar &&
        _searchQuery.isNotEmpty) {
      _searchController.clear();
      setState(() => _searchQuery = '');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _folderTabController.dispose();
    _folderPageController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _toggleMultiSelect(String threadId) {
    HapticFeedback.selectionClick();
    setState(() {
      if (!_multiSelectedIds.remove(threadId)) {
        _multiSelectedIds.add(threadId);
      }
    });
  }

  void _clearMultiSelect() {
    if (_multiSelectedIds.isEmpty) return;
    setState(_multiSelectedIds.clear);
  }

  Future<void> _setArchiveHidden(bool hidden) async {
    if (_archiveBannerHidden == hidden) return;
    setState(() => _archiveBannerHidden = hidden);
    await ref.read(localStorageServiceProvider).setArchiveBannerHidden(hidden);
  }

  Future<void> _handleAvatarPeek(
    ChatThread thread,
    String? currentUserAvatarUrl,
  ) async {
    if (_isMultiSelectMode) {
      _toggleMultiSelect(thread.id);
      return;
    }
    final action = await ChatPeekPreviewModal.show(
      context,
      thread: thread,
      avatarUrlOverride:
          thread.id == 'pocket' ? currentUserAvatarUrl : null,
    );
    if (action == null || !mounted) return;
    final notifier = ref.read(chatProvider.notifier);
    switch (action) {
      case ChatPeekAction.openChat:
        _openThread(thread);
      case ChatPeekAction.toggleRead:
        if (thread.unreadCount > 0) {
          await notifier.markThreadRead(thread.id);
        } else {
          await notifier.markThreadUnread(thread.id);
        }
      case ChatPeekAction.togglePin:
        await notifier.togglePinThread(thread.id);
      case ChatPeekAction.toggleMute:
        await notifier.toggleMuteThread(thread.id);
      case ChatPeekAction.toggleArchive:
        await notifier.toggleArchiveThread(thread.id);
      case ChatPeekAction.deleteChat:
        await _promptAndScheduleDelete([thread], currentUserAvatarUrl);
    }
  }

  Future<void> _promptAndScheduleDelete(
    List<ChatThread> targets,
    String? currentUserAvatarUrl,
  ) async {
    if (targets.isEmpty) return;
    final decision = await DeleteChatDialog.show(
      context,
      threads: targets,
      currentUserAvatarUrl: currentUserAvatarUrl,
    );
    if (decision.action == DeleteChatActionType.cancel || !mounted) return;

    _clearMultiSelect();
    final ids = targets.map((t) => t.id).toList();
    final isClearOnly = decision.action == DeleteChatActionType.clearHistory;

    if (!isClearOnly &&
        _selectedThreadId != null &&
        ids.contains(_selectedThreadId)) {
      setState(() {
        _selectedThreadId = null;
        _selectedRecipientName = null;
      });
    }

    final pipeline = ref.read(chatDeletionPipelineProvider.notifier);
    pipeline.scheduleDeletion(
      chatIds: ids,
      deleteForBoth: decision.deleteForBoth,
      clearHistoryOnly: isClearOnly,
    );

    final label = isClearOnly
        ? 'History cleared'
        : (targets.length == 1
            ? 'Chat with ${targets.first.name} deleted'
            : '${targets.length} chats deleted');

    UndoCountdownSnackBar.show(
      context,
      message: label,
      onUndo: () => pipeline.undo(ids),
    );
  }

  void _openThread(ChatThread thread) {
    if (MediaQuery.of(context).size.width >= 860) {
      setState(() {
        _selectedThreadId = thread.id;
        _selectedRecipientName = thread.name;
      });
    } else {
      context.push('/connect/${thread.id}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatProvider).value;
    final pendingDeleteIds = ref.watch(chatDeletionPipelineProvider);
    final allStories = ref.watch(storiesProvider).value ?? const <StoryItem>[];
    final currentUser = ref.watch(userProvider).value;
    final currentUserName = (currentUser?.name.trim().isNotEmpty ?? false)
        ? currentUser!.name.trim()
        : ((currentUser?.username?.trim().isNotEmpty ?? false)
            ? currentUser!.username!.trim()
            : 'You');

    if (chatState == null) {
      return Scaffold(
        backgroundColor: context.colors.background,
        body: Center(
          child: CircularProgressIndicator(color: context.colors.questBlue),
        ),
      );
    }

    final visibleThreads = chatState.threads
        .where((t) => !pendingDeleteIds.contains(t.id))
        .toList();
    if (_selectedThreadId != null &&
        _selectedThreadId != 'ai_coach' &&
        !visibleThreads.any((t) => t.id == _selectedThreadId)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedThreadId != null) {
          setState(() {
            _selectedThreadId = null;
            _selectedRecipientName = null;
          });
        }
      });
    }
    final archivedThreads =
        visibleThreads.where((t) => t.isArchived).toList();
    final selectedThreads = visibleThreads
        .where((t) => _multiSelectedIds.contains(t.id))
        .toList();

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
        // Contextual Multi-Select Action Bar
        AnimatedSize(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: _isMultiSelectMode
              ? ChatListSelectionBar(
                  selectedCount: selectedThreads.length,
                  allPinned: selectedThreads.isNotEmpty &&
                      selectedThreads.every((t) => t.isPinned),
                  allMuted: selectedThreads.isNotEmpty &&
                      selectedThreads.every((t) => t.isMuted),
                  anyUnread: selectedThreads.any((t) => t.unreadCount > 0),
                  onClearSelection: _clearMultiSelect,
                  onBatchPin: () async {
                    final allPin = selectedThreads.every((t) => t.isPinned);
                    final notifier = ref.read(chatProvider.notifier);
                    for (final t in selectedThreads) {
                      if (t.isPinned == allPin) {
                        await notifier.togglePinThread(t.id);
                      }
                    }
                    _clearMultiSelect();
                  },
                  onBatchMute: () async {
                    final allMute = selectedThreads.every((t) => t.isMuted);
                    final notifier = ref.read(chatProvider.notifier);
                    for (final t in selectedThreads) {
                      if (t.isMuted == allMute) {
                        await notifier.toggleMuteThread(t.id);
                      }
                    }
                    _clearMultiSelect();
                  },
                  onBatchToggleRead: () async {
                    final markRead =
                        selectedThreads.any((t) => t.unreadCount > 0);
                    final notifier = ref.read(chatProvider.notifier);
                    for (final t in selectedThreads) {
                      if (markRead) {
                        await notifier.markThreadRead(t.id);
                      } else {
                        await notifier.markThreadUnread(t.id);
                      }
                    }
                    _clearMultiSelect();
                  },
                  onBatchArchive: () async {
                    final notifier = ref.read(chatProvider.notifier);
                    for (final t in selectedThreads) {
                      if (t.id == 'pocket' ||
                          t.id == 'ai_coach' ||
                          t.isAiCoach) {
                        continue;
                      }
                      if (!t.isArchived) {
                        await notifier.toggleArchiveThread(t.id);
                      }
                    }
                    _clearMultiSelect();
                  },
                  onBatchDelete: () => _promptAndScheduleDelete(
                    selectedThreads,
                    currentUser?.avatarUrl,
                  ),
                )
              : const SizedBox.shrink(),
        ),

        // Collapsible Inline Search Bar
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: widget.showSearchBar && !_isMultiSelectMode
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

        ChatFolderTabBar(
          controller: _folderTabController,
          threads: visibleThreads,
        ),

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
                  currentUserName: currentUserName,
                  currentUserAvatarUrl: currentUser?.avatarUrl,
                  onOpenCreator: () => context.push('/create'),
                );
              }
              final folderThreads = visibleThreads.where((t) {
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
                  archivedThreads.isNotEmpty &&
                  !_archiveBannerHidden;

              if (folderThreads.isEmpty && !showArchiveBanner) {
                return MessagesEmptyState(
                  isSearching: _searchQuery.isNotEmpty,
                );
              }

              return NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  // Pull-down overscroll at top of list reveals Hidden Archive
                  if (_archiveBannerHidden &&
                      archivedThreads.isNotEmpty &&
                      folder == ChatFolder.all) {
                    if (notification is OverscrollNotification &&
                        notification.metrics.pixels <= 0 &&
                        notification.overscroll < -18) {
                      HapticFeedback.mediumImpact();
                      _setArchiveHidden(false);
                    } else if (notification is ScrollUpdateNotification &&
                        notification.metrics.pixels < -42) {
                      HapticFeedback.mediumImpact();
                      _setArchiveHidden(false);
                    }
                  }
                  return false;
                },
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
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
                        onHideBanner: () => _setArchiveHidden(true),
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
                        final isTyping = tileRef
                                .watch(isPeerTypingProvider(thread.id))
                                .value ??
                            false;
                        return TelegramChatListTile(
                          thread: thread,
                          avatarUrlOverride: thread.id == 'pocket'
                              ? currentUser?.avatarUrl
                              : null,
                          isSelected: _selectedThreadId == thread.id,
                          isMultiSelected:
                              _multiSelectedIds.contains(thread.id),
                          isTyping: isTyping,
                          hasUnviewedStory: hasUnviewedStory,
                          onAvatarStoryTap:
                              !_isMultiSelectMode && contactStories != null
                                  ? () => StoryViewerModalV2.show(
                                        context,
                                        customStories: contactStories,
                                        initialIndex: 0,
                                      )
                                  : null,
                          onAvatarLongPress: () => _handleAvatarPeek(
                            thread,
                            currentUser?.avatarUrl,
                          ),
                          onTap: () {
                            if (_isMultiSelectMode) {
                              _toggleMultiSelect(thread.id);
                            } else {
                              _openThread(thread);
                            }
                          },
                          onLongPress: () => _toggleMultiSelect(thread.id),
                          onSwipeRightTogglePin: _isMultiSelectMode
                              ? null
                              : () => ref
                                  .read(chatProvider.notifier)
                                  .togglePinThread(thread.id),
                          onSwipeLeftToggleMute: _isMultiSelectMode
                              ? null
                              : () => ref
                                  .read(chatProvider.notifier)
                                  .toggleMuteThread(thread.id),
                        );
                      },
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );

    final listPaneWithFabs = PopScope(
      canPop: !_isMultiSelectMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isMultiSelectMode) {
          _clearMultiSelect();
        }
      },
      child: Stack(
        children: [
          listPane,
          if (!_isMultiSelectMode)
            Positioned(
              right: 12,
              bottom: 14,
              child: MessagesFabColumn(
                isStoriesTab: ChatFolder.values[_folderTabController.index] ==
                    ChatFolder.stories,
                onOpenAiCoach: () {
                  if (MediaQuery.of(context).size.width >= 860) {
                    setState(() {
                      _selectedThreadId = 'ai_coach';
                      _selectedRecipientName = 'Cortex AI';
                    });
                  } else {
                    context.push('/connect/ai_coach');
                  }
                },
              ),
            ),
        ],
      ),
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
}
