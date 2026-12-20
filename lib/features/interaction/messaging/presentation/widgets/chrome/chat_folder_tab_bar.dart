import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

/// Standard Telegram-style chat folders rendered inside Connect -> Chats.
enum ChatFolder {
  stories('Stories'),
  all('All'),
  direct('Direct'),
  groups('Groups'),
  channels('Channels');

  final String label;
  const ChatFolder(this.label);

  bool matches(ChatThread t) {
    if (t.isArchived) return false;
    switch (this) {
      case ChatFolder.stories:
        return false;
      case ChatFolder.all:
        return true;
      case ChatFolder.direct:
        return !t.isGroup && !t.isChannel && !t.isAiCoach;
      case ChatFolder.groups:
        return t.isGroup;
      case ChatFolder.channels:
        return t.isChannel;
    }
  }
}

class ChatFolderUnreadStats {
  final int unreadChats;
  final bool hasUnmutedUnread;

  const ChatFolderUnreadStats({
    required this.unreadChats,
    required this.hasUnmutedUnread,
  });

  static ChatFolderUnreadStats compute(
    ChatFolder folder,
    List<ChatThread> threads,
  ) {
    int unreadChats = 0;
    bool hasUnmuted = false;
    for (final t in threads) {
      if (!folder.matches(t)) continue;
      if (t.unreadCount > 0) {
        unreadChats++;
        if (!t.isMuted) hasUnmuted = true;
      }
    }
    return ChatFolderUnreadStats(
      unreadChats: unreadChats,
      hasUnmutedUnread: hasUnmuted,
    );
  }
}

/// Telegram-style 40dp horizontally scrollable Folder TabBar with unread-chat
/// counter pills (accent blue when unmuted unread exists; muted grey when all
/// unread chats in that folder are muted).
class ChatFolderTabBar extends StatelessWidget {
  final TabController controller;
  final List<ChatThread> threads;

  const ChatFolderTabBar({
    super.key,
    required this.controller,
    required this.threads,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Center(
      child: IntrinsicWidth(
        child: Container(
          height: 38,
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.border),
          ),
          child: TabBar(
          controller: controller,
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          dividerColor: Colors.transparent,
          indicatorSize: TabBarIndicatorSize.tab,
          indicator: BoxDecoration(
            color: colors.questBlue,
            borderRadius: BorderRadius.circular(16),
          ),
          labelColor: Colors.white,
          unselectedLabelColor: colors.textMuted,
          labelPadding: const EdgeInsets.symmetric(horizontal: 12),
          labelStyle: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
          unselectedLabelStyle: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
          onTap: (_) => HapticFeedback.selectionClick(),
          tabs: ChatFolder.values.map((folder) {
            final stats = ChatFolderUnreadStats.compute(folder, threads);
            return Tab(
              height: 32,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(folder.label),
                  if (stats.unreadChats > 0) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: stats.hasUnmutedUnread
                            ? colors.crimson
                            : colors.textMuted.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        stats.unreadChats > 99
                            ? '99+'
                            : '${stats.unreadChats}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }).toList(),
        ),
      ),
      ),
    );
  }
}
