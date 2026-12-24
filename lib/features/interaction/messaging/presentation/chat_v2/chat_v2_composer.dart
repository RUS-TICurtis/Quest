import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

/// Adaptive WhatsApp + Telegram hybrid composer bar:
/// - Reply / Edit preview banner
/// - Emoji toggle + 1..6 line auto-expanding pill TextField
/// - Paperclip + auto-hiding Camera inside the pill
/// - Far-right morphing Mic / Video Note / Send button (150ms scale/fade)
class ChatV2Composer extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final ChatMessage? replyingTo;
  final ChatMessage? editingMessage;
  final bool showEmojiPanel;
  final bool isVideoNoteMode;
  final bool hasText;
  final ValueChanged<String> onChanged;
  final VoidCallback onSend;
  final VoidCallback onToggleEmoji;
  final VoidCallback onOpenAttachmentSheet;
  final VoidCallback onOpenCamera;
  final VoidCallback onToggleMicVideoMode;
  final VoidCallback onStartVoiceRecording;
  final VoidCallback onCancelReplyOrEdit;

  const ChatV2Composer({
    super.key,
    required this.controller,
    required this.focusNode,
    this.replyingTo,
    this.editingMessage,
    required this.showEmojiPanel,
    required this.isVideoNoteMode,
    required this.hasText,
    required this.onChanged,
    required this.onSend,
    required this.onToggleEmoji,
    required this.onOpenAttachmentSheet,
    required this.onOpenCamera,
    required this.onToggleMicVideoMode,
    required this.onStartVoiceRecording,
    required this.onCancelReplyOrEdit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      decoration: BoxDecoration(
        color: colors.background,
        border: Border(
          top: BorderSide(
            color: colors.border.withValues(alpha: 0.45),
            width: 0.5,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (replyingTo != null || editingMessage != null)
              _ReplyEditBanner(
                isEditing: editingMessage != null,
                title: editingMessage != null
                    ? 'Edit message'
                    : (replyingTo!.isMe
                        ? 'You'
                        : (replyingTo!.senderName ?? 'Reply')),
                preview: (editingMessage ?? replyingTo)!.text,
                onCancel: onCancelReplyOrEdit,
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: colors.border.withValues(alpha: 0.45),
                          width: 0.5,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          IconButton(
                            icon: Icon(
                              showEmojiPanel
                                  ? LucideIcons.keyboard
                                  : LucideIcons.smile,
                              size: 21,
                              color: colors.textSecondary,
                            ),
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              onToggleEmoji();
                            },
                            tooltip: showEmojiPanel ? 'Keyboard' : 'Emoji',
                          ),
                          Expanded(
                            child: TextField(
                              controller: controller,
                              focusNode: focusNode,
                              textCapitalization: TextCapitalization.sentences,
                              minLines: 1,
                              maxLines: 6,
                              keyboardType: TextInputType.multiline,
                              textInputAction: TextInputAction.newline,
                              onChanged: onChanged,
                              style: TextStyle(
                                color: colors.textPrimary,
                                fontSize: 15.5,
                                height: 1.38,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Message',
                                hintStyle: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 15.5,
                                ),
                                filled: false,
                                isDense: true,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 11,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              LucideIcons.paperclip,
                              size: 20,
                              color: colors.textSecondary,
                            ),
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              onOpenAttachmentSheet();
                            },
                            tooltip: 'Attach',
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 150),
                            curve: Curves.easeOutCubic,
                            child: hasText
                                ? const SizedBox.shrink()
                                : IconButton(
                                    icon: Icon(
                                      LucideIcons.camera,
                                      size: 20,
                                      color: colors.textSecondary,
                                    ),
                                    onPressed: () {
                                      HapticFeedback.selectionClick();
                                      onOpenCamera();
                                    },
                                    tooltip: 'Camera',
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Morphing Primary Action Button (Mic / Video Note / Send)
                  GestureDetector(
                    onTap: () {
                      if (hasText) {
                        HapticFeedback.mediumImpact();
                        onSend();
                      } else {
                        HapticFeedback.selectionClick();
                        onToggleMicVideoMode();
                      }
                    },
                    onLongPress: hasText
                        ? null
                        : () {
                            HapticFeedback.heavyImpact();
                            onStartVoiceRecording();
                          },
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: colors.questBlue,
                        shape: BoxShape.circle,
                      ),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 150),
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.85, end: 1.0)
                                .animate(anim),
                            child: child,
                          ),
                        ),
                        child: hasText
                            ? const Padding(
                                key: ValueKey('send_icon'),
                                padding: EdgeInsets.only(left: 2),
                                child: Icon(
                                  LucideIcons.sendHorizontal,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              )
                            : Icon(
                                isVideoNoteMode
                                    ? LucideIcons.video
                                    : LucideIcons.mic,
                                key: ValueKey(
                                  isVideoNoteMode ? 'video_icon' : 'mic_icon',
                                ),
                                color: Colors.white,
                                size: 21,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReplyEditBanner extends StatelessWidget {
  final bool isEditing;
  final String title;
  final String preview;
  final VoidCallback onCancel;

  const _ReplyEditBanner({
    required this.isEditing,
    required this.title,
    required this.preview,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 6),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(
            color: colors.border.withValues(alpha: 0.35),
            width: 0.5,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 2.5,
            height: 30,
            decoration: BoxDecoration(
              color: colors.questBlue,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Icon(
            isEditing ? LucideIcons.pencil : LucideIcons.reply,
            size: 16,
            color: colors.questBlue,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.questBlue,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  preview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(LucideIcons.x, size: 18, color: colors.textMuted),
            onPressed: onCancel,
            tooltip: 'Cancel',
          ),
        ],
      ),
    );
  }
}
