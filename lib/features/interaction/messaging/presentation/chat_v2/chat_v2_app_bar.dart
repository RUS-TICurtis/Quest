import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

/// Glassmorphic top header for [ChatV2Screen] that morphs smoothly into a
/// contextual multi-select action bar when messages are selected.
class ChatV2AppBar extends StatelessWidget implements PreferredSizeWidget {
  final ChatThread thread;
  final bool isPeerTyping;
  final int selectedCount;
  final bool canReplySelected;
  final bool canInfoSelected;
  final VoidCallback onBack;
  final VoidCallback onOpenInfo;
  final VoidCallback? onVoiceCall;
  final VoidCallback? onVideoCall;
  final VoidCallback onSearch;
  final VoidCallback onToggleMute;
  final VoidCallback onClearChat;
  final VoidCallback onClearSelection;
  final VoidCallback onReplySelected;
  final VoidCallback onStarSelected;
  final VoidCallback onPinSelected;
  final VoidCallback onCopySelected;
  final VoidCallback onForwardSelected;
  final VoidCallback onDeleteSelected;
  final VoidCallback onInfoSelected;

  const ChatV2AppBar({
    super.key,
    required this.thread,
    required this.isPeerTyping,
    required this.selectedCount,
    required this.canReplySelected,
    required this.canInfoSelected,
    required this.onBack,
    required this.onOpenInfo,
    this.onVoiceCall,
    this.onVideoCall,
    required this.onSearch,
    required this.onToggleMute,
    required this.onClearChat,
    required this.onClearSelection,
    required this.onReplySelected,
    required this.onStarSelected,
    required this.onPinSelected,
    required this.onCopySelected,
    required this.onForwardSelected,
    required this.onDeleteSelected,
    required this.onInfoSelected,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  String _subtitleText() {
    if (isPeerTyping) return 'typing...';
    if (thread.isChannel) {
      final count = thread.memberCount ?? 1;
      return '$count ${count == 1 ? 'subscriber' : 'subscribers'}';
    }
    if (thread.isGroup) {
      final count = thread.memberCount ?? 2;
      return '$count members';
    }
    if (thread.isOnline) return 'online';
    if (thread.lastSeenText != null && thread.lastSeenText!.isNotEmpty) {
      return thread.lastSeenText!;
    }
    return thread.isAiCoach ? 'always available' : 'tap for info';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isSelecting = selectedCount > 0;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: 0.84),
            border: Border(
              bottom: BorderSide(
                color: colors.border.withValues(alpha: 0.45),
                width: 0.5,
              ),
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: kToolbarHeight,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: isSelecting
                    ? _buildSelectionBar(colors)
                    : _buildNormalBar(context, colors),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNormalBar(BuildContext context, AppColorsExtension colors) {
    final subtitle = _subtitleText();
    final isActiveStatus = isPeerTyping || thread.isOnline;

    return Row(
      key: const ValueKey('normal_bar'),
      children: [
        IconButton(
          icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary, size: 22),
          onPressed: onBack,
          tooltip: 'Back',
        ),
        Expanded(
          child: InkWell(
            onTap: onOpenInfo,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AppAvatar(
                        avatarUrl: thread.avatarUrl,
                        name: thread.title,
                        radius: 19,
                      ),
                      if (!thread.isGroup && !thread.isChannel && thread.isOnline)
                        Positioned(
                          right: -1,
                          bottom: -1,
                          child: Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              color: colors.emerald,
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
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          thread.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 1),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: Text(
                            subtitle,
                            key: ValueKey(subtitle),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isActiveStatus
                                  ? colors.questBlue
                                  : colors.textSecondary,
                              fontSize: 12.5,
                              fontWeight: isActiveStatus
                                  ? FontWeight.w500
                                  : FontWeight.w400,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!thread.isChannel && !thread.isAiCoach && onVideoCall != null)
          IconButton(
            icon: Icon(LucideIcons.video, color: colors.textPrimary, size: 20),
            onPressed: () {
              HapticFeedback.lightImpact();
              onVideoCall?.call();
            },
            tooltip: 'Video call',
          ),
        if (!thread.isChannel && !thread.isAiCoach && onVoiceCall != null)
          IconButton(
            icon: Icon(LucideIcons.phone, color: colors.textPrimary, size: 19),
            onPressed: () {
              HapticFeedback.lightImpact();
              onVoiceCall?.call();
            },
            tooltip: 'Voice call',
          ),
        PopupMenuButton<String>(
          icon: Icon(LucideIcons.ellipsisVertical,
              color: colors.textPrimary, size: 20),
          color: colors.surface,
          onSelected: (value) {
            HapticFeedback.selectionClick();
            switch (value) {
              case 'search':
                onSearch();
              case 'media':
                onOpenInfo();
              case 'mute':
                onToggleMute();
              case 'clear':
                onClearChat();
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'search', child: Text('Search')),
            const PopupMenuItem(
              value: 'media',
              child: Text('Media, links, and docs'),
            ),
            PopupMenuItem(
              value: 'mute',
              child: Text(
                thread.isMuted ? 'Unmute notifications' : 'Mute notifications',
              ),
            ),
            const PopupMenuItem(value: 'clear', child: Text('Clear chat')),
          ],
        ),
      ],
    );
  }

  Widget _buildSelectionBar(AppColorsExtension colors) {
    return Row(
      key: const ValueKey('selection_bar'),
      children: [
        IconButton(
          icon: Icon(LucideIcons.x, color: colors.textPrimary, size: 21),
          onPressed: onClearSelection,
          tooltip: 'Cancel',
        ),
        Text(
          '$selectedCount',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const Spacer(),
        if (canReplySelected)
          IconButton(
            icon: Icon(LucideIcons.reply, color: colors.textPrimary, size: 20),
            onPressed: onReplySelected,
            tooltip: 'Reply',
          ),
        IconButton(
          icon: Icon(LucideIcons.star, color: colors.textPrimary, size: 19),
          onPressed: onStarSelected,
          tooltip: 'Star',
        ),
        if (canReplySelected)
          IconButton(
            icon: Icon(LucideIcons.pin, color: colors.textPrimary, size: 19),
            onPressed: onPinSelected,
            tooltip: 'Pin',
          ),
        IconButton(
          icon: Icon(LucideIcons.copy, color: colors.textPrimary, size: 19),
          onPressed: onCopySelected,
          tooltip: 'Copy',
        ),
        IconButton(
          icon: Icon(LucideIcons.forward, color: colors.textPrimary, size: 20),
          onPressed: onForwardSelected,
          tooltip: 'Forward',
        ),
        IconButton(
          icon: Icon(LucideIcons.trash2, color: colors.crimson, size: 19),
          onPressed: onDeleteSelected,
          tooltip: 'Delete',
        ),
        if (canInfoSelected)
          IconButton(
            icon: Icon(LucideIcons.info, color: colors.textPrimary, size: 19),
            onPressed: onInfoSelected,
            tooltip: 'Info',
          ),
      ],
    );
  }
}
