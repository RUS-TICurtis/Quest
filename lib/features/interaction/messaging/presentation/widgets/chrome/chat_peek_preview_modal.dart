import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

enum ChatPeekAction {
  openChat,
  voiceCall,
  videoCall,
  toggleRead,
  togglePin,
  toggleMute,
  toggleArchive,
  deleteChat,
}

/// Telegram-style Chat Peek modal triggered by long-pressing a chat avatar.
///
/// Renders a blurred backdrop + floating preview card (~88% width, ~58% height)
/// showing the recent message stream WITHOUT calling `markThreadRead`, paired
/// with a floating quick-action menu underneath.
class ChatPeekPreviewModal extends StatelessWidget {
  final ChatThread thread;
  final String? avatarUrlOverride;

  const ChatPeekPreviewModal({
    super.key,
    required this.thread,
    this.avatarUrlOverride,
  });

  static Future<ChatPeekAction?> show(
    BuildContext context, {
    required ChatThread thread,
    String? avatarUrlOverride,
  }) {
    HapticFeedback.mediumImpact();
    return showGeneralDialog<ChatPeekAction>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss preview',
      barrierColor: Colors.black.withValues(alpha: 0.38),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (ctx, _, _) => ChatPeekPreviewModal(
        thread: thread,
        avatarUrlOverride: avatarUrlOverride,
      ),
      transitionBuilder: (ctx, anim, _, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final size = MediaQuery.sizeOf(context);
    final cardWidth = (size.width * 0.88).clamp(280.0, 440.0);
    final cardHeight = (size.height * 0.52).clamp(260.0, 460.0);
    final recent = thread.messages.length > 14
        ? thread.messages.sublist(thread.messages.length - 14)
        : thread.messages;
    final resolvedAvatar =
        (avatarUrlOverride != null && avatarUrlOverride!.isNotEmpty)
            ? avatarUrlOverride
            : thread.avatarUrl;
    final isSystem =
        thread.id == 'pocket' || thread.id == 'ai_coach' || thread.isAiCoach;

    return GestureDetector(
      onTap: () => Navigator.of(context).pop(),
      child: Material(
        color: Colors.transparent,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 1. Floating Chat Stream Preview Card
                    GestureDetector(
                      onTap: () =>
                          Navigator.of(context).pop(ChatPeekAction.openChat),
                      child: Container(
                        width: cardWidth,
                        height: cardHeight,
                        decoration: BoxDecoration(
                          color: colors.background,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: colors.border),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black54,
                              blurRadius: 24,
                              offset: Offset(0, 10),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            // Header
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surface,
                                border: Border(
                                  bottom: BorderSide(color: colors.border),
                                ),
                              ),
                              child: Row(
                                children: [
                                  AppAvatar(
                                    name: thread.name,
                                    avatarUrl: resolvedAvatar,
                                    radius: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          thread.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: colors.textPrimary,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          thread.isOnline
                                              ? 'online'
                                              : (thread.isChannel
                                                  ? 'Channel preview'
                                                  : (thread.isGroup
                                                      ? 'Group preview'
                                                      : 'Tap to open chat')),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: thread.isOnline
                                                ? colors.emerald
                                                : colors.textMuted,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (!isSystem &&
                                      !thread.isChannel &&
                                      !thread.isGroup &&
                                      (thread.otherUserId?.isNotEmpty ??
                                          false)) ...[
                                    IconButton(
                                      tooltip: 'Voice call',
                                      icon: Icon(
                                        LucideIcons.phone,
                                        color: colors.questBlue,
                                        size: 19,
                                      ),
                                      onPressed: () {
                                        HapticFeedback.lightImpact();
                                        Navigator.of(context)
                                            .pop(ChatPeekAction.voiceCall);
                                      },
                                    ),
                                    IconButton(
                                      tooltip: 'Video call',
                                      icon: Icon(
                                        LucideIcons.video,
                                        color: colors.emerald,
                                        size: 19,
                                      ),
                                      onPressed: () {
                                        HapticFeedback.lightImpact();
                                        Navigator.of(context)
                                            .pop(ChatPeekAction.videoCall);
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            // Read-only recent messages
                            Expanded(
                              child: recent.isEmpty
                                  ? Center(
                                      child: Text(
                                        'No messages yet',
                                        style: TextStyle(
                                          color: colors.textMuted,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    )
                                  : ListView.builder(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      itemCount: recent.length,
                                      itemBuilder: (context, idx) {
                                        final m = recent[idx];
                                        final isMe = m.isMe;
                                        final snippet = m.text.trim().isNotEmpty
                                            ? m.text.trim()
                                            : _fallbackMediaLabel(m.type);
                                        return Align(
                                          alignment: isMe
                                              ? Alignment.centerRight
                                              : Alignment.centerLeft,
                                          child: Container(
                                            margin: const EdgeInsets.symmetric(
                                              vertical: 3,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 11,
                                              vertical: 7,
                                            ),
                                            constraints: BoxConstraints(
                                              maxWidth: cardWidth * 0.76,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isMe
                                                  ? colors.questBlue
                                                      .withValues(alpha: 0.9)
                                                  : colors.card,
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.end,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  snippet,
                                                  maxLines: 4,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: isMe
                                                        ? Colors.white
                                                        : colors.textPrimary,
                                                    fontSize: 13.5,
                                                    height: 1.32,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  m.time,
                                                  style: TextStyle(
                                                    color: isMe
                                                        ? Colors.white70
                                                        : colors.textMuted,
                                                    fontSize: 10.5,
                                                    fontFeatures: const [
                                                      FontFeature
                                                          .tabularFigures(),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 2. Floating Action Menu Card
                    Container(
                      width: (cardWidth * 0.72).clamp(220.0, 280.0),
                      decoration: BoxDecoration(
                        color: colors.surface.withValues(alpha: 0.96),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: colors.border),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black45,
                            blurRadius: 16,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _PeekMenuAction(
                            icon: thread.unreadCount > 0
                                ? LucideIcons.mailCheck
                                : LucideIcons.mail,
                            label: thread.unreadCount > 0
                                ? 'Mark as read'
                                : 'Mark as unread',
                            onTap: () => Navigator.of(context)
                                .pop(ChatPeekAction.toggleRead),
                          ),
                          _PeekMenuAction(
                            icon: thread.isPinned
                                ? LucideIcons.pinOff
                                : LucideIcons.pin,
                            label: thread.isPinned ? 'Unpin' : 'Pin to top',
                            onTap: () => Navigator.of(context)
                                .pop(ChatPeekAction.togglePin),
                          ),
                          _PeekMenuAction(
                            icon: thread.isMuted
                                ? LucideIcons.bell
                                : LucideIcons.bellOff,
                            label: thread.isMuted ? 'Unmute' : 'Mute',
                            onTap: () => Navigator.of(context)
                                .pop(ChatPeekAction.toggleMute),
                          ),
                          if (!isSystem)
                            _PeekMenuAction(
                              icon: thread.isArchived
                                  ? LucideIcons.archiveRestore
                                  : LucideIcons.archive,
                              label:
                                  thread.isArchived ? 'Unarchive' : 'Archive',
                              onTap: () => Navigator.of(context)
                                  .pop(ChatPeekAction.toggleArchive),
                            ),
                          _PeekMenuAction(
                            icon: LucideIcons.trash2,
                            label: isSystem ? 'Clear history' : 'Delete',
                            isDestructive: true,
                            showDivider: false,
                            onTap: () => Navigator.of(context)
                                .pop(ChatPeekAction.deleteChat),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _fallbackMediaLabel(MessageType type) {
    switch (type) {
      case MessageType.image:
        return 'Photo';
      case MessageType.video:
      case MessageType.roundVideo:
        return 'Video';
      case MessageType.voiceNote:
        return 'Voice message';
      case MessageType.file:
        return 'File';
      case MessageType.poll:
        return 'Poll';
      case MessageType.sticker:
        return 'Sticker';
      case MessageType.gif:
        return 'GIF';
      default:
        return 'Message';
    }
  }
}

class _PeekMenuAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isDestructive;
  final bool showDivider;

  const _PeekMenuAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isDestructive = false,
    this.showDivider = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = isDestructive ? colors.crimson : colors.textPrimary;

    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          border: showDivider
              ? Border(
                  bottom: BorderSide(
                    color: colors.border.withValues(alpha: 0.5),
                  ),
                )
              : null,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Icon(icon, size: 18, color: fg),
          ],
        ),
      ),
    );
  }
}
